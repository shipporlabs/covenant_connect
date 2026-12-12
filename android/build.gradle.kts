allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// Some plugins (file_picker) still compile against android-34, but
// flutter_plugin_android_lifecycle now requires 36. Raise every plugin
// module to at least 36; this only changes the SDK they compile
// against, not targetSdk or minSdk. Must come before evaluationDependsOn.
subprojects {
    if (project.name != "app") {
        afterEvaluate {
            val android = extensions.findByName("android") ?: return@afterEvaluate
            try {
                val current = android.javaClass.getMethod("getCompileSdkVersion").invoke(android) as String?
                val level = current?.removePrefix("android-")?.toIntOrNull() ?: 0
                if (level < 36) {
                    android.javaClass
                        .getMethod("compileSdkVersion", Int::class.javaPrimitiveType)
                        .invoke(android, 36)
                }
            } catch (_: Exception) {
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
