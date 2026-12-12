cmake_minimum_required(VERSION 3.27)

project(hyprland-stylus
  DESCRIPTION "Pen taps, press and hold, barrel buttons and a pen cursor for Hyprland"
  VERSION 0.1.0
  LANGUAGES CXX
)

set(CMAKE_CXX_STANDARD 23)

add_library(stylus SHARED main.cpp)
set_target_properties(stylus PROPERTIES PREFIX "")
# Hyprland's headers define inline globals, which must resolve to the compositor's own
target_compile_options(stylus PRIVATE -fno-gnu-unique)

find_package(PkgConfig REQUIRED)
pkg_check_modules(deps REQUIRED IMPORTED_TARGET
  hyprland
  libdrm
  libinput
  libudev
  pixman-1
  wayland-server
  xkbcommon
)
target_link_libraries(stylus PRIVATE PkgConfig::deps)

install(TARGETS stylus LIBRARY DESTINATION lib/hyprland-stylus)
