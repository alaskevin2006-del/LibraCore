cmake_minimum_required(VERSION 3.16)

project(server VERSION 0.1 LANGUAGES CXX)

# Complete backend is the default. Keep the original milestone build reproducible.
option(LIBRA_BUILD_WEEK8 "Build the original read-only week-eight service" OFF)
if(NOT LIBRA_BUILD_WEEK8)
    include(CTest)
    add_subdirectory(backend)
    return()
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Drogon REQUIRED)

# Read-only dependency extracted at a pinned ZYJ commit by deploy/prepare_zyj.py.
set(ZYJ_REPOSITORY_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../build/dependencies/zyj/server/src/repositories"
    CACHE PATH "Directory containing the unmodified ZYJ BookRepository")
if(NOT EXISTS "${ZYJ_REPOSITORY_DIR}/BookRepository.cc")
    message(FATAL_ERROR "Run python deploy/prepare_zyj.py first (or set ZYJ_REPOSITORY_DIR).")
endif()

# 源码自动收集：新增 controllers / services / repositories 下的 .cpp 无需改本文件
file(GLOB_RECURSE SERVER_SOURCES CONFIGURE_DEPENDS
    ${CMAKE_CURRENT_SOURCE_DIR}/src/*.cpp
)

if(NOT SERVER_SOURCES)
    message(FATAL_ERROR
        "server/src 下没有找到 .cpp 源文件。\n"
        "请先执行 drogon_ctl create project 生成入口文件，或手动创建 src/main.cpp。")
endif()

add_executable(${PROJECT_NAME} ${SERVER_SOURCES})
target_sources(${PROJECT_NAME} PRIVATE "${ZYJ_REPOSITORY_DIR}/BookRepository.cc")

target_include_directories(${PROJECT_NAME}
    PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include ${ZYJ_REPOSITORY_DIR}
)

target_link_libraries(${PROJECT_NAME}
    PRIVATE Drogon::Drogon
)

# Application.cpp builds runtime configuration from environment variables.
# config/config.example.json is documentation only; no secret file is loaded.
