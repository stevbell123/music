// Mesin ArchiveMusic untuk versi PC (Windows).
// Memakai NewPipeCore & SimpleDownloader yang sama dengan aplikasi HP,
// jadi kalau YouTube berubah cukup naikkan versi NewPipeExtractor di sini
// dan di android/app/build.gradle.kts.
//
// Dibuat oleh GitHub Actions: `gradle -p desktop_engine installDist`
// menghasilkan build/install/archivemusic-engine/lib/*.jar.
plugins {
    application
}

repositories {
    mavenCentral()
    maven("https://jitpack.io")
}

dependencies {
    implementation("com.github.teamnewpipe:NewPipeExtractor:v0.27.1")
    // Untuk membaca/menulis JSON (sudah dibawa NewPipeExtractor).
    implementation("com.github.TeamNewPipe:nanojson:e9d656ddb49a412a5a0a5d5ef20ca7ef09549996")
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

sourceSets {
    main {
        java {
            srcDir("../android/app/src/main/java")
            // Hanya kode Java murni; sisanya khusus Android.
            include(
                "com/example/lagu/Engine.java",
                "com/example/lagu/NewPipeCore.java",
                "com/example/lagu/SimpleDownloader.java",
            )
        }
    }
}

application {
    mainClass.set("com.example.lagu.Engine")
}
