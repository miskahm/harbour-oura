cmake_minimum_required(VERSION 3.1)
project(harbour-oura VERSION 0.3.0 LANGUAGES CXX)

set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD 14)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt5 COMPONENTS Core Qml Quick Network REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(SAILFISHAPP REQUIRED sailfishapp)

# Demo fixtures (demo_summary.json / demo_hourly_hr.json) compiled into
# :/fixtures/... via qml/fixtures/fixtures.qrc (Qt resource, not installed).
qt5_add_resources(OURA_RESOURCES qml/fixtures/fixtures.qrc)

add_executable(harbour-oura
    src/main.cpp
    src/exchange.h
    src/ouracontroller.h
    src/ouracontroller.cpp
    ${OURA_RESOURCES}
)

target_link_libraries(harbour-oura
    Qt5::Core Qt5::Qml Qt5::Quick Qt5::Network
    ${SAILFISHAPP_LIBRARIES}
)
target_include_directories(harbour-oura PRIVATE ${SAILFISHAPP_INCLUDE_DIRS})

# --- Rust BLE helper (prebuilt by build-helper.sh; NOT compiled here) -------
option(OURA_INSTALL_HELPER "Install the prebuilt helper to libexec/harbour-oura" ON)
set(OURA_HELPER_BINARY "${CMAKE_SOURCE_DIR}/prebuilt/oura-sailfish-helper")
if(OURA_INSTALL_HELPER)
    if(EXISTS "${OURA_HELPER_BINARY}")
        # Relative "libexec" installs under CMAKE_INSTALL_PREFIX (/usr in the
        # Sailfish SDK / mb2), i.e. /usr/libexec/harbour-oura on device.
        install(PROGRAMS "${OURA_HELPER_BINARY}" DESTINATION libexec/harbour-oura)
    else()
        message(FATAL_ERROR
            "Prebuilt helper not found at:\n"
            "  ${OURA_HELPER_BINARY}\n"
            "Run ./build-helper.sh first to cross-build the Rust helper, or\n"
            "configure with -DOURA_INSTALL_HELPER=OFF for host dev builds.")
    endif()
endif()

install(TARGETS harbour-oura RUNTIME DESTINATION bin)
# Fixtures live only in the qrc; skip installing them alongside the QML.
install(DIRECTORY qml/ DESTINATION share/harbour-oura/qml
        PATTERN "fixtures" EXCLUDE)
install(FILES harbour-oura.desktop DESTINATION share/applications)
install(FILES icons/86x86/harbour-oura.png DESTINATION share/icons/hicolor/86x86/apps)
install(FILES icons/108x108/harbour-oura.png DESTINATION share/icons/hicolor/108x108/apps)
install(FILES icons/128x128/harbour-oura.png DESTINATION share/icons/hicolor/128x128/apps)
install(FILES icons/172x172/harbour-oura.png DESTINATION share/icons/hicolor/172x172/apps)
