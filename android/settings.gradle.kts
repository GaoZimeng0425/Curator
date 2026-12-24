pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

// 连接部分与 Mac 端、几个兄弟项目共用 remote-link，它的仓库要放在本仓库旁边
includeBuild("../../remote-link/android")

rootProject.name = "CuratorReader"
include(":app")
