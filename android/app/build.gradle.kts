// :app 单模块（261122-android-viewer）：Kotlin/Compose 只读客户端，debug-only 自用 sideload
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

android {
    namespace = "dev.curator.reader"
    compileSdk = 36

    defaultConfig {
        applicationId = "dev.curator.reader"
        minSdk = 26
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }

    buildTypes {
        release {
            // Q3 裁决：仅自用 sideload，不做签名 release/商店发行——release 不配置
            isMinifyEnabled = false
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
    }
}

dependencies {
    val composeBom = platform("androidx.compose:compose-bom:2025.10.01")
    implementation(composeBom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.navigation:navigation-compose:2.9.0")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.0")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.0")
    // Pad 形态（修订 15）：ListDetailPaneScaffold 双栏，窗宽 ≥840dp 才出（策略收 ui/pad/PadLayout.kt）。
    // adaptive 锁 1.2 线——1.3+ 要 compileSdk 37 + AGP 9.1（同 herdr-chat-bridge 的取舍）；1.2 的 API 与公开文档差很多，别按 1.3 文档改
    implementation("androidx.compose.material3.adaptive:adaptive:1.2.0")
    implementation("androidx.compose.material3.adaptive:adaptive-navigation:1.2.0")
    implementation("androidx.window:window:1.3.0")
    // 配对码、放行哪些网段、挨个试地址
    implementation("dev.local.remotelink:remote-link")
    // FR7.1：连接配置持久化（host/port/token）
    implementation("androidx.datastore:datastore-preferences:1.1.7")
    // 数据面：DTO 与服务端 RemoteReadModels 同形（kotlinx-serialization + Retrofit）
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("com.squareup.retrofit2:retrofit:2.11.0")
    implementation("com.jakewharton.retrofit:retrofit2-kotlinx-serialization-converter:1.0.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    // FR4.1：封面/预览图加载
    implementation("io.coil-kt:coil-compose:2.7.0")
    // 2026-12-24：README 里的 .svg 图（用户点头；与 coil-compose 同版本）
    implementation("io.coil-kt:coil-svg:2.7.0")
    // coil-svg 2.7.0 自己带的就是这一版，写明是为了直接调它；升 coil-svg 时一起核对
    implementation("com.caverock:androidsvg-aar:1.4")
    // FR7.1：扫码配对
    implementation("com.journeyapps:zxing-android-embedded:4.3.0")
    implementation("androidx.appcompat:appcompat:1.7.0")
    // 2026-11-23：WebView 内容算法暗化（原文态/B 站播放器随主题暗色化）
    implementation("androidx.webkit:webkit:1.12.1")
    // FR2.2/FR5.1：markdown 正文渲染
    implementation("com.halilibo.compose-richtext:richtext-commonmark:1.0.0-alpha02")
    implementation("com.halilibo.compose-richtext:richtext-ui-material3:1.0.0-alpha02")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.jetbrains.kotlinx:kotlinx-coroutines-test:1.9.0")
    testImplementation("com.squareup.okhttp3:mockwebserver:4.12.0")
}
