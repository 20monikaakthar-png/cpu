# rv64gc-ada Makefile — strictly single-threaded (-j1) & memory-bounded
CXX      := g++
CXXFLAGS := -std=c++20 -O1 -g0 -Wall -Wextra

.PHONY: all oracle_test hygiene lint synth clean

all: hygiene oracle_test

hygiene:
	python3 scripts/sv_hygiene_check.py

oracle_test: tb/diff/diff_main
	./tb/diff/diff_main

tb/diff/diff_main: tb/diff/diff_main.cpp tb/oracle/rv64_oracle.hpp tb/oracle/sparse_mem.hpp
	$(CXX) $(CXXFLAGS) -o $@ tb/diff/diff_main.cpp

lint:
	bash scripts/lint.sh

synth:
	bash scripts/synth_telemetry.sh

clean:
	rm -f tb/diff/diff_main
