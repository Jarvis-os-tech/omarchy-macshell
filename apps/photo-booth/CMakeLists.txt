cmake_minimum_required(VERSION 3.21)
project(wacos-photo-booth LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 DBus Multimedia Test)

# Everything but main.cpp, shared by the app and the tests.
file(GLOB wacos-photo-booth_sources CONFIGURE_DEPENDS src/*.cpp src/*.h)
list(REMOVE_ITEM wacos-photo-booth_sources ${CMAKE_SOURCE_DIR}/src/main.cpp)
add_library(wacos-photo-booth_core STATIC ${wacos-photo-booth_sources})
target_include_directories(wacos-photo-booth_core PUBLIC src)
target_link_libraries(wacos-photo-booth_core PUBLIC
  Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::DBus Qt6::Multimedia)
target_compile_options(wacos-photo-booth_core PUBLIC -Wall -Wextra)

add_executable(wacos-photo-booth src/main.cpp src/resources.qrc)
target_link_libraries(wacos-photo-booth PRIVATE wacos-photo-booth_core)

enable_testing()
add_executable(wacos-photo-booth_tests tests/wacos-photo-booth_tests.cpp src/resources.qrc)
target_link_libraries(wacos-photo-booth_tests PRIVATE wacos-photo-booth_core Qt6::Test)
add_test(NAME wacos-photo-booth_tests COMMAND wacos-photo-booth_tests)
set_tests_properties(wacos-photo-booth_tests PROPERTIES ENVIRONMENT QT_QPA_PLATFORM=offscreen)

include(GNUInstallDirs)
install(TARGETS wacos-photo-booth RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES share/wacos-photo-booth.desktop DESTINATION ${CMAKE_INSTALL_DATADIR}/applications)
install(FILES share/wacos-photo-booth.svg DESTINATION ${CMAKE_INSTALL_DATADIR}/icons/hicolor/scalable/apps)
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/wacos-photo-booth)
