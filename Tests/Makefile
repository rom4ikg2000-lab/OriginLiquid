# Host-side unit tests for the portable OriginLiquid core.
# Requires only g++ — no Theos, no Apple SDK.

CXX      ?= g++
CXXFLAGS := -std=c++17 -O2 -Wall -Wextra -Wno-unused-parameter -I. -I../Engine -I../Engine/Physics -I../Engine/Input -I../Core

CORE_SRC := \
	../Engine/Physics/OLPhysicsEngine.cpp \
	../Engine/Physics/OLSpringSimulation.cpp \
	../Engine/Physics/OLWaveSimulation.cpp \
	../Engine/Input/OLInputFilter.cpp \
	../Engine/OLGeometry.cpp \
	../Core/OLStateMachine.cpp

BIN := ol_core_tests

.PHONY: all run clean

all: $(BIN)

$(BIN): test_core.cpp $(CORE_SRC)
	$(CXX) $(CXXFLAGS) $^ -o $@

run: $(BIN)
	./$(BIN)

clean:
	rm -f $(BIN)
