cmake_minimum_required(VERSION 3.16)

project(client VERSION 0.1 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt6 REQUIRED COMPONENTS Quick Network)

qt_standard_project_setup(REQUIRES 6.10)

# Content of downloaded design from Figma to Qt or similar
if (EXISTS "${CMAKE_CURRENT_LIST_DIR}/importedcontent/CMakeLists.txt")
    add_subdirectory(${CMAKE_CURRENT_LIST_DIR}/importedcontent)
endif()

option(LIBRA_CLIENT_TESTING "Build real Qt integration runner" OFF)
set(LIBRA_CLIENT_ENTRY src/main.cpp)
if(LIBRA_CLIENT_TESTING)
    find_package(Qt6 REQUIRED COMPONENTS QuickTest)
    set(LIBRA_CLIENT_ENTRY ../tests/client/main.cpp)
endif()

qt_add_executable(appclient
    ${LIBRA_CLIENT_ENTRY}
    network/ApiClient.cpp
    network/ApiClient.h
    network/BookService.cpp
    network/BookService.h
)

qt_add_qml_module(appclient
    URI client
    SOURCES AdminCsvReader.h AdminCsvWriter.h
    QML_FILES
        qml/admin/AdminAnnouncementsPage.qml
        qml/admin/AdminBooksPage.qml
        qml/admin/AdminButton.qml
        qml/admin/AdminChart.qml
        qml/admin/AdminCsvImportPage.qml
        qml/admin/AdminField.qml
        qml/admin/AdminHome.qml
        qml/admin/AdminIndexPage.qml
        qml/admin/AdminLoansPage.qml
        qml/admin/AdminReadersPage.qml
        qml/admin/BookCopiesDialog.qml
        qml/auth/LoginPage.qml
        qml/components/AnnouncementCard.qml
        qml/components/ApiRequest.qml
        qml/components/BookCard.qml
        qml/components/BookCarousel.qml
        qml/components/BookGridView.qml
        qml/components/BookListView.qml
        qml/components/BookSearchBar.qml
        qml/components/BorrowConfirmDialog.qml
        qml/components/FavoriteStore.qml
        qml/components/NavigationButton.qml
        qml/components/ReaderNavigation.qml
        qml/Main.qml
        qml/reader/AnnouncementPage.qml
        qml/reader/BookDetailPage.qml
        qml/reader/ChangePasswordPage.qml
        qml/reader/MyFavoritesPage.qml
        qml/reader/MyLoansPage.qml
        qml/reader/ProfilePage.qml
        qml/reader/ReaderBooksPage.qml
        qml/reader/ReaderHome.qml
        qml/reader/ReaderIndexPage.qml

)

# 图片、图标等静态资源（放入 resources/ 后在 QML 中以 "qrc:/..." 引用）
# qt_add_resources(appclient "appclient_resources"
#     PREFIX "/"
#     FILES
#         resources/app.ico
# )

# Qt for iOS sets MACOSX_BUNDLE_GUI_IDENTIFIER automatically since Qt 6.1.
# If you are developing for iOS or macOS you should consider setting an
# explicit, fixed bundle identifier manually though.
set_target_properties(appclient PROPERTIES
#    MACOSX_BUNDLE_GUI_IDENTIFIER com.example.appclient
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

target_link_libraries(appclient
    PRIVATE Qt6::Quick Qt6::Network
)

install(TARGETS appclient
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

if(LIBRA_CLIENT_TESTING)
    target_link_libraries(appclient PRIVATE Qt6::QuickTest)
endif()
