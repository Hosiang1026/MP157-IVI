add_library(ivi-hal-display STATIC
    display/LinuxBacklight.cpp
)
target_include_directories(ivi-hal-display PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/display)
target_link_libraries(ivi-hal-display PUBLIC Qt6::Core)
target_compile_features(ivi-hal-display PUBLIC cxx_std_17)

add_library(ivi-hal-gps STATIC
    gps/GpsSerialPort.cpp
)
target_include_directories(ivi-hal-gps PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/gps)
target_link_libraries(ivi-hal-gps PUBLIC Qt6::Core)
target_compile_features(ivi-hal-gps PUBLIC cxx_std_17)

add_library(ivi-hal-audio STATIC
    audio/LocalAudioBackend.cpp
)
target_include_directories(ivi-hal-audio PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/audio)
target_link_libraries(ivi-hal-audio PUBLIC Qt6::Core)
if(WIN32)
    target_link_libraries(ivi-hal-audio PUBLIC winmm)
elseif(UNIX)
    find_package(ALSA)
    if(ALSA_FOUND)
        target_compile_definitions(ivi-hal-audio PUBLIC IVI_HAVE_ALSA=1)
        target_include_directories(ivi-hal-audio PUBLIC ${ALSA_INCLUDE_DIRS})
        target_link_libraries(ivi-hal-audio PUBLIC ${ALSA_LIBRARIES})
    endif()
endif()
target_compile_features(ivi-hal-audio PUBLIC cxx_std_17)

add_library(ivi-hal-camera STATIC
    camera/CameraCapture.cpp
)
target_include_directories(ivi-hal-camera PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/camera)
target_link_libraries(ivi-hal-camera PUBLIC Qt6::Core Qt6::Gui)
if(WIN32)
    target_link_libraries(ivi-hal-camera PUBLIC strmiids ole32 oleaut32)
endif()
target_compile_features(ivi-hal-camera PUBLIC cxx_std_17)

add_library(ivi-hal-can STATIC
    can/SocketCanBus.cpp
)
target_include_directories(ivi-hal-can PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/can)
target_link_libraries(ivi-hal-can PUBLIC Qt6::Core)
target_compile_features(ivi-hal-can PUBLIC cxx_std_17)

add_library(ivi-hal-input STATIC
    input/LinuxEvdevKeys.cpp
)
target_include_directories(ivi-hal-input PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/input)
target_link_libraries(ivi-hal-input PUBLIC Qt6::Core)
target_compile_features(ivi-hal-input PUBLIC cxx_std_17)

if(UNIX)
    target_sources(ivi-hal-audio PRIVATE audio/LinuxAlsaVolume.cpp)
    target_include_directories(ivi-hal-audio PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/audio)
endif()
