cmake_minimum_required(VERSION 3.10)
set(PROJECT_NAME "phonon_flutter")
project(${PROJECT_NAME} LANGUAGES CXX)

set(PLUGIN_NAME "phonon_flutter_plugin")
add_library(${PLUGIN_NAME} SHARED
  "phonon_flutter_plugin.cc"
)
apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter)
target_link_libraries(${PLUGIN_NAME} PRIVATE PkgConfig::GTK)

# The Phonon runtime is prebuilt for x86_64 Linux (scripts/build_native.sh).
# Flutter installs and ships every file listed here beside the plugin library,
# where dart:ffi opens it by name (lib/src/bindings.dart).
set(PTTS_ARCH "x64")
set(PTTS_PREBUILT "${CMAKE_CURRENT_SOURCE_DIR}/linux/lib/${PTTS_ARCH}/libptts_ffi.so")
if(EXISTS "${PTTS_PREBUILT}")
  add_custom_command(TARGET ${PLUGIN_NAME} POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${PTTS_PREBUILT}" "${CMAKE_CURRENT_BINARY_DIR}/libptts_ffi.so"
    VERBATIM)
  set(phonon_flutter_bundled_libraries
    "${CMAKE_CURRENT_BINARY_DIR}/libptts_ffi.so"
    PARENT_SCOPE)
else()
  message(WARNING "phonon_flutter: libptts_ffi.so not found for ${PTTS_ARCH}; speech will not work")
endif()
