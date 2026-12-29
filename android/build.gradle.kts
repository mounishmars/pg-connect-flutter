allprojects {
    repositories {
        google()
        mavenCentral()
    }
    

configurations.configureEach {
        resolutionStrategy {
            force("org.jetbrains:annotations:26.0.2")
            force("com.google.android.gms:play-services-maps:19.2.0")
            force("org.jetbrains.kotlin:kotlin-stdlib:2.5.0")
            force("org.jetbrains.kotlin:kotlin-compiler-embeddable:2.5.0")
            force("com.google.maps.android:android-maps-utils:8.1.0")

        }
    }

    configurations.configureEach {
        if (name == "androidLintTool" || name.startsWith("unified-test-platform-")) {
            resolutionStrategy.eachDependency {
                if (requested.group == "org.apache.commons" &&
                    requested.name == "commons-lang3" && requested.version == "3.16.0") {
                    useVersion("3.22.0")
                    because("Fix the vulnerable version used by Android build tools")
                }
                if (requested.group == "org.apache.httpcomponents" &&
                    requested.name == "httpclient" && requested.version == "4.5.6") {
                    useVersion("4.5.13")
                    because("Fix the vulnerable version used by Android build tools")
                }
                if (requested.group == "com.google.guava" &&
                    requested.name == "guava" &&
                    requested.version in listOf("32.0.1-jre", "33.4.0-jre")) {
                    useVersion("33.7.2-jre")
                    because("Fix the vulnerable version used by Android build tools")
                }
                if (requested.group == "org.bouncycastle" &&
                    requested.name in listOf("bcpkix-jdk18on", "bcprov-jdk18on", "bcutil-jdk18on") &&
                    requested.version == "1.79") {
                    useVersion("1.85")
                    because("Update the Android build tools' security provider")
                }
                if (requested.group == "org.jetbrains.kotlin" &&
                    requested.name == "kotlin-stdlib" &&
                    requested.version in listOf("1.8.21", "1.9.0", "2.2.10", "2.4.0")) {
                    useVersion("2.5.0")
                    because("Update the Kotlin runtime used by Android build tools")
                }
                if (name.startsWith("unified-test-platform-") &&
                    requested.group == "io.netty" &&
                    requested.version in listOf("4.1.93.Final", "4.1.110.Final")) {
                    useVersion("4.1.142.Final")
                    because("Fix vulnerable Netty modules in the Android test platform")
                }
            }
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    plugins.withId("com.android.library") {
        extensions.configure<com.android.build.api.variant.LibraryAndroidComponentsExtension>("androidComponents") {
            finalizeDsl { android ->
                android.compileSdk = 37
                android.compileSdkMinor = 1
            }
        }
        when (project.name) {
            "stripe_android" -> {
                dependencies.add(
                    "implementation",
                    dependencies.platform("org.jetbrains.kotlinx:kotlinx-serialization-bom:1.13.0")
                )
                dependencies.add(
                    "implementation",
                    dependencies.platform("androidx.compose:compose-bom:2024.01.00")
                )
            }
            "firebase_core" -> dependencies.constraints.add(
                "implementation",
                "com.google.android.gms:play-services-basement:18.9.0"
            )
            "razorpay_flutter" -> dependencies.constraints.add(
               "implementation",
                "com.google.android.gms:play-services-maps:19.2.0"
            )
            "package_info_plus" -> dependencies.constraints.add(
                "implementation",
                "org.jetbrains.kotlin:kotlin-stdlib:2.5.0"
            )
        }
    }

    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}



tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
