package com.wordminer.prototype

import android.util.AtomicFile
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.util.UUID

internal data class LocalProfile(val id: String, val name: String, val course: Course)
internal data class LocalSession(val profile: LocalProfile, val game: Game)
internal data class LocalProfileSummary(val profile: LocalProfile, val level: Int?)
internal class ProfileNameException(message: String) : IllegalArgumentException(message)

internal interface LocalProfileFiles {
    fun read(file: File): String
    fun write(file: File, data: String)
}

private object AtomicLocalProfileFiles : LocalProfileFiles {
    override fun read(file: File): String = AtomicFile(file).readFully().toString(Charsets.UTF_8)

    override fun write(file: File, data: String) {
        val atomic = AtomicFile(file)
        val stream = atomic.startWrite()
        try {
            stream.write(data.toByteArray(Charsets.UTF_8))
            atomic.finishWrite(stream)
        } catch (error: IOException) {
            atomic.failWrite(stream)
            throw error
        }
    }
}

/** A slot's identity and campaign are one atomic file. A bad file cannot discard a registry or other slots. */
internal class LocalProfileRepository(
    private val filesDir: File,
    private val content: Content,
    private val files: LocalProfileFiles = AtomicLocalProfileFiles,
    private val reportError: (String, Throwable) -> Unit = { _, _ -> },
) {
    private val directory = File(filesDir, "local-profiles")
    private val rejectedSaveMessage by lazy { Game(content, content.availableCourses.first(), "{}").message }

    private data class Record(val profile: LocalProfile, val updatedAt: Long, val campaign: String?)

    fun list(): List<LocalProfileSummary> = records().map { record ->
        LocalProfileSummary(record.profile, campaign(record)?.studyLevel)
    }

    fun create(course: Course, nickname: String): LocalSession {
        require(course in content.availableCourses)
        val known = records().map { it.profile.name }
        val requested = nickname.trim()
        if (requested.length > NAME_LIMIT || requested.any(Char::isISOControl)) {
            throw ProfileNameException("별명은 ${NAME_LIMIT}자 이내로 입력해 주세요.")
        }
        if (known.any { it.equals(requested, ignoreCase = true) }) {
            throw ProfileNameException("이미 쓰고 있는 별명이에요. 다른 별명을 입력해 주세요.")
        }
        val name = requested.ifEmpty { defaultName(course, known) }
        val id = generateSequence { UUID.randomUUID().toString() }.first { !exists(slotFile(it)) }
        return LocalSession(LocalProfile(id, name, course), Game(content, course)).also(::save)
    }

    fun resume(id: String): LocalSession? {
        val record = readRecord(id) ?: return null
        return campaign(record)?.let { LocalSession(record.profile, it) }
    }

    fun save(session: LocalSession) {
        require(session.profile.course == session.game.course)
        write(session, System.currentTimeMillis())
    }

    fun reset(id: String) {
        val record = readRecord(id) ?: throw IOException("Local profile is unavailable")
        save(LocalSession(record.profile, Game(content, record.profile.course)))
    }

    fun migrateLegacy() {
        val known = records().map { it.profile.name }.toMutableList()
        for (course in content.availableCourses) {
            // The deterministic ID is also the migration marker. Reset replaces its campaign, never the ID.
            val id = "legacy-${course.key}"
            if (exists(slotFile(id))) continue
            val base = File(filesDir, "campaign-${course.key}.json")
            // Respect the old AtomicFile backup if present without invoking its in-place recovery.
            val original = backup(base).takeIf(File::exists) ?: base
            if (!original.exists()) continue
            try {
                val game = decode(course, original.readText()) ?: continue
                val name = defaultName(course, known)
                write(LocalSession(LocalProfile(id, name, course), game), original.lastModified())
                known.add(name)
            } catch (error: Exception) {
                reportError("Legacy campaign could not be migrated: ${course.key}", error)
            }
        }
    }

    private fun write(session: LocalSession, now: Long) {
        val profile = session.profile
        if (!directory.isDirectory && !directory.mkdirs()) throw IOException("Cannot create local profile directory")
        val data = JSONObject().apply {
            put("version", RECORD_VERSION)
            put("id", profile.id)
            put("name", profile.name)
            put("course", profile.course.key)
            put("updatedAt", now)
            put("campaign", JSONObject(session.game.save()))
        }
        files.write(slotFile(profile.id), data.toString())
    }

    private fun records(): List<Record> = directory.list().orEmpty().asSequence()
        .mapNotNull { fileName -> SLOT_NAME.matchEntire(fileName)?.groupValues?.get(1) }
        .distinct()
        .mapNotNull(::readRecord)
        .sortedWith(compareByDescending<Record> { it.updatedAt }.thenBy { it.profile.id })
        .toList()

    private fun readRecord(id: String): Record? {
        if (!ID.matches(id)) return null
        val file = slotFile(id)
        if (!exists(file)) return null
        return try {
            val json = JSONObject(files.read(file))
            require(json.getInt("version") == RECORD_VERSION && json.getString("id") == id)
            val course = content.availableCourses.first { it.key == json.getString("course") }
            val name = json.getString("name")
            require(name.isNotBlank() && name.length <= NAME_LIMIT && name.none(Char::isISOControl))
            Record(LocalProfile(id, name, course), json.optLong("updatedAt"), json.optJSONObject("campaign")?.toString())
        } catch (error: Exception) {
            reportError("Local profile could not be read: $id", error)
            null
        }
    }

    private fun campaign(record: Record): Game? = record.campaign?.let { decode(record.profile.course, it) }

    private fun decode(course: Course, saved: String): Game? = try {
        // Game falls back to new progress on an invalid nonblank save and exposes that through its recovery message.
        if (saved.isBlank()) null else Game(content, course, saved).takeUnless { it.message == rejectedSaveMessage }
    } catch (error: Exception) {
        reportError("Campaign could not be decoded: ${course.key}", error)
        null
    }

    private fun slotFile(id: String): File {
        require(ID.matches(id))
        return File(directory, "profile-$id.json")
    }

    private fun exists(file: File) = file.exists() || backup(file).exists()

    private fun backup(file: File) = File(file.parentFile, "${file.name}.bak")

    private fun defaultName(course: Course, known: Collection<String>) =
        generateSequence(1) { it + 1 }.map { "${course.label} $it" }
            .first { candidate -> known.none { it.equals(candidate, ignoreCase = true) } }

    companion object {
        const val NAME_LIMIT = 24
        private const val RECORD_VERSION = 1
        private const val ID_PATTERN = "(?:legacy-[a-z]{2}|[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})"
        private val ID = Regex(ID_PATTERN)
        private val SLOT_NAME = Regex("profile-($ID_PATTERN)\\.json(?:\\.bak)?")
    }
}
