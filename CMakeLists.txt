cmake_minimum_required(VERSION 3.21)
project(KanaFlick VERSION 0.2.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
find_package(Qt6 6.5 REQUIRED COMPONENTS Quick)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(kana-flick main.cpp)
qt_add_qml_module(kana-flick
    URI KanaFlick
    VERSION 1.0
    QML_FILES main.qml FlickKey.qml KanaLogic.js
)
target_link_libraries(kana-flick PRIVATE Qt6::Quick)
install(TARGETS kana-flick RUNTIME DESTINATION bin)
install(CODE [[
    set(_desktop_dir "$ENV{DESTDIR}${CMAKE_INSTALL_PREFIX}/share/applications")
    file(MAKE_DIRECTORY "${_desktop_dir}")
    file(WRITE "${_desktop_dir}/kana-flick.desktop"
"[Desktop Entry]\nType=Application\nName=かなフリック\nName[en]=Kana Flick\nComment=日本語かなテンキーOSK\nExec=${CMAKE_INSTALL_PREFIX}/bin/kana-flick\nIcon=kana-flick\nTerminal=false\nCategories=Utility;Accessibility;\nKeywords=japanese;kana;keyboard;osk;fcitx;\nX-KDE-StartupNotify=false\n")
]])
install(FILES packaging/kana-flick.svg DESTINATION share/icons/hicolor/scalable/apps)
