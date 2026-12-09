import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.Exec
import java.util.Properties

plugins {
    id("com.android.application") version "8.13.2"
    id("org.jetbrains.kotlin.android") version "2.2.21"
}

val webProject = rootProject.projectDir.parentFile
// Public client identifiers only. local.properties is ignored and debug never receives these values.
val leaderboardLocal = Properties().apply {
    providers.fileContents(rootProject.layout.projectDirectory.file("local.properties"))
        .asText.orNull?.reader()?.use { load(it) }
}
val leaderboardFields = mapOf(
    "LEADERBOARD_ENDPOINT" to "WORDMINER_LEADERBOARD_ENDPOINT",
    "LEADERBOARD_FIREBASE_APP_ID" to "WORDMINER_FIREBASE_ANDROID_APP_ID",
    "LEADERBOARD_FIREBASE_PROJECT_ID" to "WORDMINER_FIREBASE_PROJECT_ID",
    "LEADERBOARD_FIREBASE_API_KEY" to "WORDMINER_FIREBASE_API_KEY",
)
fun leaderboardConfig(envName: String): String =
    (providers.environmentVariable(envName).orNull ?: leaderboardLocal.getProperty(envName)).orEmpty().trim()
fun javaStringLiteral(value: String): String = value.asSequence().joinToString("", "\"", "\"") {
    when (it) {
        '"' -> "\\\""
        '\\' -> "\\\\"
        '\n' -> "\\n"
        '\r' -> "\\r"
        '\t' -> "\\t"
        else -> if (it.code < 32) "\\%03o".format(it.code) else it.toString()
    }
}
val generatedAssets = layout.buildDirectory.dir("generated/wordminerAssets")
val exportContent by tasks.registering(Exec::class) {
    val exporter = rootProject.file("tools/export-content.cjs")
    inputs.file(exporter)
    inputs.dir(webProject.resolve("data")).withPathSensitivity(PathSensitivity.RELATIVE)
    inputs.dir(webProject.resolve("assets")).withPathSensitivity(PathSensitivity.RELATIVE)
    outputs.dir(generatedAssets)
    doFirst { generatedAssets.get().asFile.deleteRecursively() }
    workingDir = webProject
    commandLine(
        providers.gradleProperty("wordMinerNode").getOrElse("node"),
        exporter,
        generatedAssets.get().asFile,
    )
}

android {
    namespace = "com.wordminer.prototype"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.wordminer.prototype"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
        leaderboardFields.keys.forEach { buildConfigField("String", it, "\"\"") }
    }

    buildFeatures.buildConfig = true
    buildTypes.named("release") {
        leaderboardFields.forEach { (field, envName) ->
            buildConfigField("String", field, javaStringLiteral(leaderboardConfig(envName)))
        }
    }

    sourceSets.named("main") {
        assets.srcDir(generatedAssets)
    }
    androidResources {
        noCompress += listOf("mp3", "wav")
    }
    testOptions.unitTests.all {
        it.inputs.file(generatedAssets.map { dir -> dir.file("content.json") })
            .withPathSensitivity(PathSensitivity.RELATIVE)
        it.systemProperty("wordMinerContent", generatedAssets.get().file("content.json").asFile.absolutePath)
        it.dependsOn(exportContent)
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

kotlin {
    jvmToolchain(17)
}

tasks.named("preBuild").configure { dependsOn(exportContent) }

dependencies {
    implementation("com.google.firebase:firebase-appcheck-playintegrity:20.1.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}
