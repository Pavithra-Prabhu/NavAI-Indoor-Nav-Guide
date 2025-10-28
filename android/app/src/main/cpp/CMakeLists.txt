# CMakeLists.txt
cmake_minimum_required(VERSION 3.10.2)
project("navai_engine")

# Set library name and sources
add_library(navai_engine SHARED native_lib.cpp)

# For a minimal example no extra includes/libs required.
# If you later add ORB-SLAM3 you'll add include_directories and link libraries here.

# Default compile options
target_compile_options(navai_engine PRIVATE -Wall -Wextra -Wno-unused-parameter)
