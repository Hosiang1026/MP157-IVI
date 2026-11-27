add_library(ivi-bluetooth STATIC
    BluetoothDevices.cpp
    BluetoothRfcomm.cpp
    BluetoothMediaHub.cpp
    BluetoothPairAgent.cpp
    BluetoothMapClient.cpp
    BluetoothAncsClient.cpp
)

target_include_directories(ivi-bluetooth PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(ivi-bluetooth PUBLIC Qt6::Core Qt6::Network ivi-core)
if(WIN32)
    target_link_libraries(ivi-bluetooth PUBLIC Bthprops ws2_32)
elseif(UNIX)
    find_package(Qt6 QUIET COMPONENTS DBus)
    if(Qt6DBus_FOUND)
        target_link_libraries(ivi-bluetooth PUBLIC Qt6::DBus)
        target_compile_definitions(ivi-bluetooth PUBLIC IVI_HAS_QT_DBUS=1)
    endif()
endif()
target_compile_features(ivi-bluetooth PUBLIC cxx_std_17)
