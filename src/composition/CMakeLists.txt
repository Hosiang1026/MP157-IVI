add_library(ivi-composition STATIC
    IviOrchestrator.cpp
)

target_include_directories(ivi-composition PUBLIC ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(ivi-composition PUBLIC ivi-core ivi-bluetooth ivi-carplay ivi-androidauto)
target_compile_features(ivi-composition PUBLIC cxx_std_17)
