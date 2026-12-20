.PHONY: all build run check
all: build
build:
	python3 -E -B tools/build.py
run:
	python3 -E -B tools/build.py --run
check:
	python3 -E -B ../tests/check_repository.py
	python3 -E -B tools/check_layout.py
