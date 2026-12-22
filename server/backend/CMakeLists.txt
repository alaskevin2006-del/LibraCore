cmake_minimum_required(VERSION 3.16)
project(libracore_backend VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Drogon REQUIRED)
find_package(OpenSSL REQUIRED)
find_package(Threads REQUIRED)
find_package(PNG REQUIRED)
find_package(JPEG REQUIRED)

# 业务共享库：数据访问、校验、安全、封面存储与各业务服务。
add_library(libra_backend
    src/Validator.cpp
    src/Security.cpp
    src/CoverStorage.cpp
    src/Repository.cpp
    src/services/ApiService.cpp
    src/services/AuthService.cpp
    src/services/CatalogService.cpp
    src/services/LoanService.cpp
    src/services/ReaderService.cpp
    src/services/RecommendationService.cpp
    src/HttpApiServer.cpp
)
target_include_directories(libra_backend PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/include)
target_link_libraries(libra_backend PUBLIC Drogon::Drogon OpenSSL::Crypto Threads::Threads PNG::PNG JPEG::JPEG)
target_compile_options(libra_backend PRIVATE -Wall -Wextra -Wpedantic)

# 服务进程主入口。
add_executable(libracore-server src/main.cpp)
target_link_libraries(libracore-server PRIVATE libra_backend)

# 管理员初始化命令行工具（独立一次性程序，非服务进程）。
add_executable(libracore-admin src/admin_main.cpp)
target_link_libraries(libracore-admin PRIVATE libra_backend)

include(CTest)
if(BUILD_TESTING)
  add_executable(backend-unit ../../tests/backend/unit.cpp)
  target_link_libraries(backend-unit PRIVATE libra_backend)
  add_test(NAME backend-unit COMMAND backend-unit)
endif()
