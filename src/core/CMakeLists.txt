add_library(ivi-core STATIC
    AppListModel.cpp
    AppCatalog.cpp
    AudioFocus.cpp
    SystemState.cpp
    VehicleState.cpp
    CameraService.cpp
    MediaSession.cpp
    CallSession.cpp
    NotificationSession.cpp
    NavSession.cpp
    MapTiles.cpp
    WallpaperStore.cpp
    WeatherService.cpp
    DlnaRenderer.cpp
    FfmpegUrlPlayer.cpp
    RadioSession.cpp
    PodcastSession.cpp
    StreamSession.cpp
    FileBrowser.cpp
    GpsSource.cpp
    UpdateService.cpp
)

target_include_directories(ivi-core PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(ivi-core PUBLIC Qt6::Core Qt6::Gui Qt6::Network Qt6::Concurrent ivi-hal-gps ivi-hal-audio ivi-hal-camera)
if(UNIX)
    target_link_libraries(ivi-core PUBLIC ivi-hal-display ivi-hal-can ivi-hal-input)
endif()
if(WIN32)
    target_link_libraries(ivi-core PUBLIC comdlg32 wlanapi)
elseif(UNIX)
    target_link_libraries(ivi-core PUBLIC ${CMAKE_DL_LIBS})
endif()
target_compile_features(ivi-core PUBLIC cxx_std_17)
