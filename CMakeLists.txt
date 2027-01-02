cmake_minimum_required(VERSION 3.1)
project(harbour-oura VERSION 0.17.1 LANGUAGES CXX)

set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD 14)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt5 COMPONENTS Core Qml Quick Network DBus REQUIRED)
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
    Qt5::Core Qt5::Qml Qt5::Quick Qt5::Network Qt5::DBus
    ${SAILFISHAPP_LIBRARIES}
)
target_include_directories(harbour-oura PRIVATE ${SAILFISHAPP_INCLUDE_DIRS})

# One packaged executable. Run the linked Rust CLI in a child for process isolation.
set(OURA_BACKEND "${CMAKE_SOURCE_DIR}/prebuilt/liboura_sailfish_helper.a")
if(NOT EXISTS "${OURA_BACKEND}")
    message(FATAL_ERROR "Run ./build-helper.sh to cross-build the Rust backend")
endif()
set_target_properties(harbour-oura PROPERTIES POSITION_INDEPENDENT_CODE ON
    LINK_FLAGS "-pie -Wl,--exclude-libs,ALL -Wl,--gc-sections")
target_link_libraries(harbour-oura "${OURA_BACKEND}" dl pthread m rt util)
install(FILES src/DBUS-COPYING DESTINATION share/harbour-oura)

install(TARGETS harbour-oura RUNTIME DESTINATION bin)
# Fixtures live only in the qrc; skip installing them alongside the QML.
install(DIRECTORY qml/ DESTINATION share/harbour-oura/qml
        PATTERN "fixtures" EXCLUDE)
install(FILES harbour-oura.desktop DESTINATION share/applications)
install(FILES icons/86x86/harbour-oura.png DESTINATION share/icons/hicolor/86x86/apps)
install(FILES icons/108x108/harbour-oura.png DESTINATION share/icons/hicolor/108x108/apps)
install(FILES icons/128x128/harbour-oura.png DESTINATION share/icons/hicolor/128x128/apps)
install(FILES icons/172x172/harbour-oura.png DESTINATION share/icons/hicolor/172x172/apps)
