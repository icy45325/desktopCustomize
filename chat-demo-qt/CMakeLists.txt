cmake_minimum_required(VERSION 3.21)
# macOS：最低支持 12（Qt 6.5+ 的要求）；必须在 project() 之前设置
set(CMAKE_OSX_DEPLOYMENT_TARGET "12.0" CACHE STRING "Minimum macOS version")
project(ChatDemoQt VERSION 1.0.0 LANGUAGES CXX)

# 没指定构建类型时默认 Release（打包、日常使用都是它；调试时显式传 -DCMAKE_BUILD_TYPE=Debug）
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "Build type" FORCE)
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 Widgets Network LinguistTools)
qt_standard_project_setup()

# macOS 上生成可双击打开的 ChatDemo.app（Linux / Windows 上 MACOSX_BUNDLE 被忽略）
set(APP_ICON ${CMAKE_SOURCE_DIR}/packaging/macos/AppIcon.icns)
set_source_files_properties(${APP_ICON} PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
qt_add_executable(ChatDemo MACOSX_BUNDLE src/main.cpp ${APP_ICON})
set_target_properties(ChatDemo PROPERTIES
    MACOSX_BUNDLE_INFO_PLIST ${CMAKE_SOURCE_DIR}/packaging/macos/Info.plist.in
    MACOSX_BUNDLE_BUNDLE_NAME "ChatDemo"
    MACOSX_BUNDLE_GUI_IDENTIFIER "dev.chatdemo.desktop"
    MACOSX_BUNDLE_ICON_FILE "AppIcon.icns"
    MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
    MACOSX_BUNDLE_BUNDLE_VERSION "${PROJECT_VERSION}"
    MACOSX_BUNDLE_COPYRIGHT "ChatDemo"
)

set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(ChatDemo
    URI ChatDemo
    VERSION 1.0
    RESOURCE_PREFIX /qt/qml
    SOURCES
        src/appdata.h
        src/models.h src/models.cpp
        src/chatstore.h src/chatstore.cpp
        src/uistatestore.h src/uistatestore.cpp
        src/windowmanager.h src/windowmanager.cpp
        src/mockserver.h src/mockserver.cpp
        src/notifier.h src/notifier.cpp
        src/selftest.h src/selftest.cpp
        src/ical.h src/ical.cpp
        src/calendarstore.h src/calendarstore.cpp
        src/hijri.h
        src/assistant.h src/assistant.cpp
        src/appsettings.h src/appsettings.cpp
    QML_FILES
        qml/Main.qml
        qml/ConversationList.qml
        qml/ChatView.qml
        qml/DetachedWindow.qml
        qml/Theme.qml
        qml/MacButton.qml
        qml/Card.qml
        qml/Avatar.qml
        qml/NavRail.qml
        qml/CalUtil.js
        qml/Icons.js
        qml/CalendarView.qml
        qml/CalSidebar.qml
        qml/MiniMonth.qml
        qml/TimeGridView.qml
        qml/MonthView.qml
        qml/YearView.qml
        qml/AgendaView.qml
        qml/TodoPanel.qml
        qml/EventChip.qml
        qml/EventEditor.qml
        qml/EventDetail.qml
        qml/SubscribeDialog.qml
        qml/DatePickerButton.qml
        qml/CheckCircle.qml
        qml/CalTextField.qml
        qml/CalCombo.qml
        qml/SidePanel.qml
        qml/SettingsDialog.qml
        qml/PanelWindow.qml
        qml/MeetingPanel.qml
        qml/PanelCalendar.qml
        qml/PanelChat.qml
        qml/AssistantPanel.qml
    RESOURCES
        data/team-sample.ics
)

# 界面翻译：源文本为中文，i18n/ChatDemo_en.ts 为英文。编译时 lrelease 生成 .qm 并嵌入到 :/i18n/。
# 改了界面文字后更新翻译：lupdate src qml -ts i18n/ChatDemo_en.ts，再填写译文。
qt_add_translations(ChatDemo
    TS_FILES i18n/ChatDemo_en.ts
    RESOURCE_PREFIX /i18n
)

target_link_libraries(ChatDemo PRIVATE
    Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Widgets Qt6::Network)

target_include_directories(ChatDemo PRIVATE src)
set_target_properties(ChatDemo PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)  # build/ChatDemo/ 已被 QML 模块目录占用
