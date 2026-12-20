.PHONY: all build run check candidate-build candidate-run
all: build
build:
	python3 -E -B tools/build.py
run:
	python3 -E -B tools/build.py --run
check:
	python3 -E -B ../tests/check_repository.py
	python3 -E -B tools/check_layout.py

# Candidate-only profile. It never overwrites the historical build or pins.
CANDIDATE_REPO ?= $(HOME)/src/open-rattle-candidate
candidate-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)"
candidate-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --run
