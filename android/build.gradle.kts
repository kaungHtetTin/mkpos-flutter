allprojects {
    repositories {
        // Optional cache for verified Flutter engine packages on slow connections.
        // Other dependencies and normal builds continue to use official repositories.
        if (System.getenv("MKPOS_USE_LOCAL_FLUTTER_CACHE") == "1") {
            mavenLocal {
                content { includeGroup("io.flutter") }
            }
        }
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
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
