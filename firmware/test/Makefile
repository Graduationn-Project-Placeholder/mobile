# Native unit tests for ecowatt_core.h. Needs only g++ (C++17).
#   make            build and run with AddressSanitizer + UBSan
#   make clean

CXX ?= g++
CXXFLAGS ?= -std=c++17 -O1 -g -Wall -Wextra -Wpedantic -Wshadow -Werror \
            -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer

BIN := build/test_ecowatt_core
SRC := test_ecowatt_core.cpp
HDR := ../esp32_pzem_node/ecowatt_core.h

.PHONY: test clean
test: $(BIN)
	./$(BIN)

$(BIN): $(SRC) $(HDR)
	mkdir -p build
	$(CXX) $(CXXFLAGS) -o $@ $(SRC)

clean:
	rm -rf build
