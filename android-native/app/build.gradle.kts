import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.Exec

plugins {
    id("com.android.application") version "8.13.2"
    id("org.jetbrains.kotlin.android") version "2.2.21"
}

val webProject = rootProject.projectDir.parentFile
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
    }

    sourceSets.named("main") {
        assets.srcDir(generatedAssets)
    }
    androidResources {
        noCompress += listOf("mp3", "wav")
    }
    testOptions.unitTests.all {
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
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20250517")
}
