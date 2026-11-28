cmake_minimum_required(VERSION 3.23)
project(NetCarePRO LANGUAGES CXX)

find_package(CURL 7.86 REQUIRED)
find_package(Threads REQUIRED)
add_executable(netcare-pro src/main.cpp)
target_compile_features(netcare-pro PRIVATE cxx_std_20)
set_target_properties(netcare-pro PROPERTIES CXX_EXTENSIONS OFF)
target_link_libraries(netcare-pro PRIVATE CURL::libcurl Threads::Threads)
if(MSVC)
    target_compile_options(netcare-pro PRIVATE /W4 /permissive-)
else()
    target_compile_options(netcare-pro PRIVATE -Wall -Wextra -Wpedantic)
endif()

include(CTest)
if(BUILD_TESTING)
    find_package(Python3 3.10 REQUIRED COMPONENTS Interpreter)
    add_test(NAME measurement_loopback
        COMMAND Python3::Interpreter "${CMAKE_CURRENT_SOURCE_DIR}/tests/smoke.py"
                "$<TARGET_FILE:netcare-pro>")
    set_tests_properties(measurement_loopback PROPERTIES TIMEOUT 30)
endif()
