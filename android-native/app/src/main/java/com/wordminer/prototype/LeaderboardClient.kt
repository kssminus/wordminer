package com.wordminer.prototype

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import com.google.android.gms.tasks.Tasks
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.appcheck.FirebaseAppCheck
import com.google.firebase.appcheck.playintegrity.PlayIntegrityAppCheckProviderFactory
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.IOException
import java.net.URI
import java.net.URL
import java.security.KeyStore
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.net.ssl.HttpsURLConnection

internal data class LeaderboardRow(val nickname: String, val score: Int)
internal data class LeaderboardQuestion(val prompt: String, val options: List<String>)
internal data class LeaderboardAttempt(val id: String, val questions: List<LeaderboardQuestion>)
internal data class LeaderboardScore(val score: Int, val total: Int)
internal data class LeaderboardAccount(val nickname: String, val savedOnDevice: Boolean = true)

internal class LeaderboardError(
    val friendlyMessage: String,
    val sessionExpired: Boolean = false,
) : IOException(friendlyMessage)

/** Shared by screens, uses application context only. All calls run on a serial IO thread. */
internal class LeaderboardClient private constructor(private val context: Context) {
    private val config = Config.fromBuild()
    val isConfigured: Boolean get() = config != null
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private val tokenStore by lazy {
        val active = requireNotNull(config)
        val binding = "${active.endpoint.toExternalForm()}|${active.appId}"
        TokenStore(context, binding.toByteArray(Charsets.UTF_8))
    }
    private var sessionLoaded = false
    private var sessionToken: String? = null

    private val appCheck by lazy {
        val active = requireNotNull(config)
        val options = FirebaseOptions.Builder()
            .setApplicationId(active.appId)
            .setProjectId(active.projectId)
            .setGcmSenderId(active.projectNumber)
            .setApiKey(active.apiKey)
            .build()
        val app = FirebaseApp.getApps(context).firstOrNull { it.name == FIREBASE_APP_NAME }
            ?: FirebaseApp.initializeApp(context, options, FIREBASE_APP_NAME)
        FirebaseAppCheck.getInstance(app).apply {
            installAppCheckProviderFactory(PlayIntegrityAppCheckProviderFactory.getInstance(), false)
        }
    }

    fun <T> execute(operation: LeaderboardClient.() -> T, complete: (Result<T>) -> Unit) {
        worker.execute {
            val result = try {
                Result.success(operation())
            } catch (error: Exception) {
                Result.failure(error)
            }
            main.post { complete(result) }
        }
    }

    fun authenticate(register: Boolean, nickname: String, password: String): LeaderboardAccount {
        val action = if (register) "register" else "login"
        val response = request(action, JSONObject().put("nickname", nickname).put("password", password))
        val token = response.getString("token")
        val canonicalNickname = response.getString("nickname")
        if (!SESSION_TOKEN.matches(token) || canonicalNickname.isBlank()) throw JSONException("Invalid account")
        // A failed encrypted write cannot leave a previous account available on the next launch.
        val saved = try {
            tokenStore.clear()
            tokenStore.write(token)
            true
        } catch (_: Exception) {
            false
        }
        sessionLoaded = true
        sessionToken = token
        return LeaderboardAccount(canonicalNickname, saved)
    }

    fun me(): LeaderboardAccount? {
        if (token() == null) return null
        return try {
            LeaderboardAccount(authenticatedRequest("me").getString("nickname"))
        } catch (error: LeaderboardError) {
            if (error.sessionExpired) null else throw error
        }
    }

    fun logout() {
        val activeToken = token()
        // End the local session even when offline or the app closes before the server responds.
        val local = runCatching { clearSession() }
        try {
            if (activeToken != null) request("logout", JSONObject(), activeToken)
        } finally {
            local.getOrThrow()
        }
    }

    fun deleteAccount() {
        authenticatedRequest("delete")
        clearSession()
    }

    fun rank(course: String): List<LeaderboardRow> {
        val rows = request("rank", coursePayload(course)).getJSONArray("rows")
        if (rows.length() > 50) throw JSONException("Invalid ranking")
        return List(rows.length()) { index ->
            val row = rows.getJSONObject(index)
            val score = row.getInt("score")
            if (score !in 0..QUESTION_COUNT) throw JSONException("Invalid ranking score")
            LeaderboardRow(row.getString("nickname"), score)
        }
    }

    fun start(course: String): LeaderboardAttempt {
        val payload = authenticatedRequest("start", coursePayload(course))
        val questions = payload.getJSONArray("questions")
        val attemptId = payload.getString("attemptId")
        if (questions.length() != QUESTION_COUNT || attemptId.isBlank()) throw JSONException("Invalid attempt")
        return LeaderboardAttempt(attemptId, List(questions.length()) { index ->
            val question = questions.getJSONObject(index)
            val options = question.getJSONArray("options")
            val prompt = question.getString("prompt")
            if (options.length() != OPTION_COUNT || prompt.isBlank()) throw JSONException("Invalid question")
            LeaderboardQuestion(prompt, List(options.length()) { options.getString(it) })
        })
    }

    fun submit(attemptId: String, answers: List<Int>): LeaderboardScore {
        require(answers.size == QUESTION_COUNT && answers.all { it in 0 until OPTION_COUNT })
        val payload = JSONObject().put("attemptId", attemptId).put("answers", JSONArray(answers))
        val response = authenticatedRequest("submit", payload)
        val total = response.getInt("total")
        val score = response.getInt("score")
        if (total != QUESTION_COUNT || score !in 0..total) throw JSONException("Invalid score")
        return LeaderboardScore(score, total)
    }

    private fun coursePayload(course: String): JSONObject {
        require(course in COURSES)
        return JSONObject().put("course", course)
    }

    private fun authenticatedRequest(action: String, fields: JSONObject = JSONObject()): JSONObject {
        val activeToken = token() ?: throw LeaderboardError(EXPIRED, sessionExpired = true)
        return try {
            request(action, fields, activeToken)
        } catch (error: LeaderboardError) {
            if (error.sessionExpired) clearSession()
            throw error
        }
    }

    private fun request(action: String, fields: JSONObject, token: String? = null): JSONObject {
        val active = config ?: throw LeaderboardError(UNCONFIGURED)
        val appToken = try {
            Tasks.await(appCheck.getAppCheckToken(false), 20, TimeUnit.SECONDS).token
        } catch (_: Exception) {
            throw LeaderboardError("공식 앱을 확인하지 못했어요. 앱 설치 상태와 인터넷 연결을 확인한 뒤 다시 시도해 주세요.")
        }
        if (!APP_CHECK_TOKEN.matches(appToken)) {
            throw LeaderboardError("공식 앱을 확인하지 못했어요. 잠시 후 다시 시도해 주세요.")
        }

        val data = fields.put("action", action).toString().toByteArray(Charsets.UTF_8)
        try {
            val connection = active.endpoint.openConnection() as HttpsURLConnection
            try {
                connection.requestMethod = "POST"
                connection.connectTimeout = 10_000
                connection.readTimeout = 12_000
                // Never send credentials, session tokens or App Check tokens to a redirect target.
                connection.instanceFollowRedirects = false
                connection.useCaches = false
                connection.doOutput = true
                connection.setFixedLengthStreamingMode(data.size)
                connection.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                connection.setRequestProperty("Accept", "application/json")
                connection.setRequestProperty("X-Firebase-AppCheck", appToken)
                token?.let { connection.setRequestProperty("Authorization", "Bearer $it") }
                connection.outputStream.use { it.write(data) }
                val status = connection.responseCode
                if (status in 300..399) throw IOException("Unexpected redirect")
                val stream = if (status in 200..299) connection.inputStream else connection.errorStream
                val json = stream?.use { input ->
                    val response = ByteArrayOutputStream()
                    val chunk = ByteArray(8192)
                    while (true) {
                        val count = input.read(chunk)
                        if (count < 0) break
                        if (response.size() + count > MAX_RESPONSE_BYTES) throw IOException("Response too large")
                        response.write(chunk, 0, count)
                    }
                    try {
                        JSONObject(response.toString("UTF-8"))
                    } catch (_: JSONException) {
                        null
                    }
                }
                if (status !in 200..299 || json?.optBoolean("ok") != true) {
                    throw responseError(status, json?.optString("error").orEmpty(), action, token != null)
                }
                return json
            } finally {
                connection.disconnect()
            }
        } finally {
            data.fill(0)
            fields.remove("password")
        }
    }

    private fun responseError(status: Int, code: String, action: String, authenticated: Boolean): LeaderboardError =
        when {
            code in setOf("app_check_required", "app_check_invalid", "invalid_app_check", "app_check_failed") ->
                LeaderboardError("서버에서 공식 앱을 확인하지 못했어요. 잠시 후 다시 시도해 주세요.")
            authenticated && code in setOf("unauthorized", "invalid_session", "session_expired", "unauthenticated") ->
                LeaderboardError(EXPIRED, sessionExpired = true)
            status == 429 || code == "rate_limited" -> LeaderboardError("요청이 너무 많아요. 잠시 쉬었다 다시 시도해 주세요.")
            action == "login" && status in setOf(400, 401, 403) -> LeaderboardError("닉네임과 비밀번호를 확인해 주세요.")
            action == "register" && status == 409 -> LeaderboardError("이미 사용 중인 닉네임이에요.")
            action == "register" && status == 400 -> LeaderboardError("닉네임과 비밀번호 조건을 확인해 주세요.")
            action == "submit" && status in setOf(404, 409, 410) ->
                LeaderboardError("이 퀴즈는 이미 제출했거나 만료됐어요. 순위를 확인하거나 새 퀴즈를 시작해 주세요.")
            else -> LeaderboardError("랭킹 서버가 요청을 처리하지 못했어요. 잠시 후 다시 시도해 주세요.")
        }

    private fun token(): String? {
        if (!isConfigured) return null
        if (!sessionLoaded) {
            sessionToken = tokenStore.read()?.takeIf(SESSION_TOKEN::matches)
            sessionLoaded = true
        }
        return sessionToken
    }

    private fun clearSession() {
        sessionToken = null
        sessionLoaded = true
        if (isConfigured) tokenStore.clear()
    }

    private data class Config(
        val endpoint: URL,
        val appId: String,
        val projectId: String,
        val projectNumber: String,
        val apiKey: String,
    ) {
        companion object {
            fun fromBuild(): Config? {
                if (BuildConfig.DEBUG) return null
                val appId = BuildConfig.LEADERBOARD_FIREBASE_APP_ID
                val projectId = BuildConfig.LEADERBOARD_FIREBASE_PROJECT_ID
                val apiKey = BuildConfig.LEADERBOARD_FIREBASE_API_KEY
                val projectNumber = FIREBASE_APP_ID.matchEntire(appId)?.groupValues?.get(1) ?: return null
                if (projectId.isBlank() || apiKey.isBlank() || projectNumber.toLongOrNull() == null) return null
                val uri = try {
                    URI(BuildConfig.LEADERBOARD_ENDPOINT)
                } catch (_: Exception) {
                    return null
                }
                if (!uri.scheme.equals("https", ignoreCase = true) || uri.host.isNullOrBlank() ||
                    uri.rawUserInfo != null || uri.rawFragment != null || uri.rawQuery != null ||
                    (uri.port != -1 && uri.port !in 1..65535)
                ) return null
                return Config(uri.toURL(), appId, projectId, projectNumber, apiKey)
            }
        }
    }

    private class TokenStore(context: Context, private val binding: ByteArray) {
        // noBackupFilesDir keeps the encrypted session out of Android backup and device transfer.
        private val file = AtomicFile(context.noBackupFilesDir.resolve("wordminer-leaderboard-session"))

        fun read(): String? = try {
            val stored = file.readFully()
            require(stored.size in (IV_BYTES + 16)..8192)
            val key = keyStore().getKey(KEY_ALIAS, null) as SecretKey
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, stored, 0, IV_BYTES))
            cipher.updateAAD(binding)
            val plaintext = cipher.doFinal(stored, IV_BYTES, stored.size - IV_BYTES)
            try {
                plaintext.toString(Charsets.UTF_8)
            } finally {
                plaintext.fill(0)
            }
        } catch (_: Exception) {
            runCatching { clear() }
            null
        }

        fun write(token: String) {
            val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
            generator.init(KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setRandomizedEncryptionRequired(true)
                .setKeySize(256)
                .build())
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, generator.generateKey())
            cipher.updateAAD(binding)
            check(cipher.iv.size == IV_BYTES)
            val plaintext = token.toByteArray(Charsets.UTF_8)
            val encrypted = try {
                cipher.doFinal(plaintext)
            } finally {
                plaintext.fill(0)
            }
            val output = file.startWrite()
            try {
                output.write(cipher.iv)
                output.write(encrypted)
                file.finishWrite(output)
            } catch (error: Exception) {
                file.failWrite(output)
                runCatching { clear() }
                throw error
            }
            if (read() != token) throw IOException("Could not save local session")
        }

        fun clear() {
            file.delete()
            val keyRemoved = runCatching { keyStore().deleteEntry(KEY_ALIAS) }.isSuccess
            val base = file.baseFile
            if (!keyRemoved && (base.exists() || base.resolveSibling("${base.name}.bak").exists() ||
                    base.resolveSibling("${base.name}.new").exists())) {
                throw IOException("Could not remove local session")
            }
        }

        private fun keyStore(): KeyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }

        companion object {
            private const val ANDROID_KEYSTORE = "AndroidKeyStore"
            private const val KEY_ALIAS = "wordminer.leaderboard.session.v1"
            private const val TRANSFORMATION = "AES/GCM/NoPadding"
            private const val IV_BYTES = 12
        }
    }

    companion object {
        const val QUESTION_COUNT = 10
        const val UNCONFIGURED = "이 앱에서는 온라인 랭킹이 아직 연결되지 않았어요. 광산 캠페인은 오프라인으로 계속할 수 있어요."
        private const val EXPIRED = "로그인이 만료됐어요. 다시 로그인해 주세요."
        private const val FIREBASE_APP_NAME = "wordminer-leaderboard"
        private const val MAX_RESPONSE_BYTES = 256 * 1024
        private const val OPTION_COUNT = 4
        private val COURSES = setOf("en", "vi", "ja", "zh")
        private val SESSION_TOKEN = Regex("[a-fA-F0-9]{64}")
        private val FIREBASE_APP_ID = Regex("1:([0-9]+):android:[a-fA-F0-9]+")
        private val APP_CHECK_TOKEN = Regex("[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+\\.[A-Za-z0-9_-]+")
        private var client: LeaderboardClient? = null

        @Synchronized
        fun get(context: Context): LeaderboardClient = client ?: LeaderboardClient(context.applicationContext).also { client = it }
    }
}
