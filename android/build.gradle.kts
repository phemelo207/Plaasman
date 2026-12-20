allprojects {
    repositories {
        google()
        mavenCentral()
    }
}
val output = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.set(output)
subprojects {
    project.layout.buildDirectory.set(output.dir(project.name))
    // Workmanager assumes AGP 9's built-in Kotlin, while file_picker still
    // requires the legacy plugin. Compile Workmanager's Kotlin in legacy mode too.
    if (name == "workmanager_android" && providers.gradleProperty("android.builtInKotlin").orNull == "false") {
        pluginManager.withPlugin("com.android.library") {
            pluginManager.apply("org.jetbrains.kotlin.android")
            tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
                compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_1_8)
            }
        }
    }
}
subprojects { project.evaluationDependsOn(":app") }
tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
