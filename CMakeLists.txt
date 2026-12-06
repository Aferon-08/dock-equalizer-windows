cmake_minimum_required(VERSION 3.25)
project(SekaiSoundbar VERSION 1.4.1 LANGUAGES CXX)

set(SOUNDBAR_RELEASE_SUFFIX "preview.1" CACHE STRING "Prerelease part of the published tag, for example preview")
set(SOUNDBAR_DISCORD_APPLICATION_ID "1574039320355020830" CACHE STRING "Public Application ID for Discord OAuth")
set(SOUNDBAR_NOTIFICATION_PUBLISHER "" CACHE STRING "Certificate subject for a signed Windows notification package")
if(WIN32 AND SOUNDBAR_NOTIFICATION_PUBLISHER)
    enable_language(RC)
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
add_compile_options("$<$<CXX_COMPILER_ID:MSVC>:/utf-8>")

find_package(Qt6 6.8.2 REQUIRED COMPONENTS Network Quick QuickControls2 ShaderTools Svg Widgets)
qt_standard_project_setup(REQUIRES 6.8)

include(CTest)
qt_add_executable(SekaiSoundbar WIN32)

# Declare the module from the project root so qmlcachegen never puts parent
# components in Windows output paths for the shared QML and JavaScript files.
set(shared_ui
    BackingLayer.qml
    BackingPhrase.qml
    DockTransition.qml
    DockLyrics.qml
    DockPartMotion.qml
    DockProgress.qml
    DockWings.qml
    FireflyScene.qml
    KaraokeLine.qml
    LandingSplashes.qml
    LyricMarker.qml
    LyricsFinale.qml
    LyricsReel.qml
    MarkerScene.qml
    MultiVoiceGlow.qml
    MultiVoiceLyrics.qml
    PlassglassProgress.qml
    SpectrumRibbon.qml
    SpectrumShape.qml
    VisualizerCapsule.qml
    WaitingDots.qml
    WavyProgress.qml
    AnalysisPolicy.js
    BackingLayout.js
    BeatTracker.js
    DockGeometry.js
    DockMaterial.js
    FireflyMotion.js
    ImportedLyrics.js
    LightMotion.js
    LyricsEnd.js
    LyricsMath.js
    LyricsTimeline.js
    MarkerLayout.js
    MarkerMotion.js
    MultiVoiceFinale.js
    MultiVoiceMath.js
    VoiceAnnotations.js
)
set(shared_assets
    assets/next.svg assets/previous.svg assets/volume.svg
    assets/discord-avatar-1.jpg assets/discord-avatar-2.jpg assets/discord-avatar-3.jpg
    assets/discord-avatar-4.jpg assets/discord-avatar-5.jpg assets/discord-avatar-6.jpg)
foreach(file IN ITEMS Main.qml ApplicationState.qml SettingsWindow.qml DiscordCall.qml DiscordCallPreview.qml
        DockDiscordCall.qml DockMiniPlayer.qml DockPresence.qml
        DockNotification.qml DockNotificationContent.qml DockNotificationIcon.qml DockVoiceParticipants.qml
        MotionCurveEditor.qml NotificationOverlay.qml NotificationQueue.qml NotificationQueueLayer.qml WifiThroughput.qml)
    set_source_files_properties("windows/qml/${file}"
        PROPERTIES QT_RESOURCE_ALIAS "${file}")
endforeach()
foreach(file IN ITEMS AlignmentDialog.qml)
    set_source_files_properties("windows/qml/${file}"
        PROPERTIES QT_RESOURCE_ALIAS "qml/${file}")
endforeach()
foreach(file IN LISTS shared_ui shared_assets)
    set_source_files_properties("${PROJECT_SOURCE_DIR}/${file}"
        PROPERTIES QT_RESOURCE_ALIAS "${file}")
endforeach()
list(TRANSFORM shared_ui PREPEND "${PROJECT_SOURCE_DIR}/")
list(TRANSFORM shared_assets PREPEND "${PROJECT_SOURCE_DIR}/")

qt_add_qml_module(SekaiSoundbar
    URI Sekai.Soundbar
    QML_FILES
        windows/qml/Main.qml
        windows/qml/AlignmentDialog.qml
        windows/qml/ApplicationState.qml
        windows/qml/DiscordCall.qml
        windows/qml/DiscordCallPreview.qml
        windows/qml/DockDiscordCall.qml
        windows/qml/DockMiniPlayer.qml
        windows/qml/DockNotification.qml
        windows/qml/DockNotificationContent.qml
        windows/qml/DockNotificationIcon.qml
        windows/qml/DockPresence.qml
        windows/qml/DockVoiceParticipants.qml
        windows/qml/MotionCurveEditor.qml
        windows/qml/NotificationOverlay.qml
        windows/qml/NotificationQueue.qml
        windows/qml/NotificationQueueLayer.qml
        windows/qml/SettingsWindow.qml
        windows/qml/WifiThroughput.qml
        ${shared_ui}
    RESOURCES ${shared_assets}
)

qt_add_shaders(SekaiSoundbar soundbar_shaders
    PREFIX "/qt/qml/Sekai/Soundbar"
    BASE "${PROJECT_SOURCE_DIR}"
    FILES
        "${PROJECT_SOURCE_DIR}/glass.frag"
        "${PROJECT_SOURCE_DIR}/liquid.frag"
        "${PROJECT_SOURCE_DIR}/notification-glass.frag"
        "${PROJECT_SOURCE_DIR}/spectrum-ribbon.frag"
)

add_subdirectory(windows)
