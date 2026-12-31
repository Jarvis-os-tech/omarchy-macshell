cmake_minimum_required(VERSION 3.21)
project(wacos-time-machine LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Test)

# Everything but main.cpp, shared by the app and the tests, so each source
# compiles once and a new file in src/ needs no line here.
file(GLOB wacos-time-machine_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM wacos-time-machine_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(wacos-time-machine_core STATIC ${wacos-time-machine_sources})
target_include_directories(wacos-time-machine_core PUBLIC src)
target_link_libraries(wacos-time-machine_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus)
target_compile_options(wacos-time-machine_core PUBLIC -Wall -Wextra)

add_executable(wacos-time-machine src/main.cpp src/resources.qrc)
target_link_libraries(wacos-time-machine PRIVATE wacos-time-machine_core)

# The tests load the real Main.qml, so they carry the resources too.
enable_testing()
add_executable(wacos-time-machine_tests tests/wacos-time-machine_tests.cpp src/resources.qrc)
target_link_libraries(wacos-time-machine_tests PRIVATE wacos-time-machine_core Qt6::Test)
add_test(NAME wacos-time-machine_tests COMMAND wacos-time-machine_tests)
set_tests_properties(wacos-time-machine_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

# `cmake --install build --prefix ~/.local` puts the app in the launcher
# before it is packaged; a package installs the same files under /usr.
include(GNUInstallDirs)
install(TARGETS wacos-time-machine RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/wacos-time-machine.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/wacos-time-machine.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/wacos-time-machine)
