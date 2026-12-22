.PHONY: all build run check candidate-build candidate-run loader15-build loader15-run target16-build target16-run memory17-build memory17-run irq18-build irq18-run trust19-build trust19-run storage20-build storage20-run device21-build device21-run sys22-build sys22-run
all: build
build:
	python3 -E -B tools/build.py
run:
	python3 -E -B tools/build.py --run
check:
	python3 -E -B ../tests/check_repository.py
	python3 -E -B tools/check_layout.py
	python3 -E -B tools/test_proof_threads.py
	python3 -E -B tools/test_storage_disk.py

# Candidate-only profile. It never overwrites the historical build or pins.
CANDIDATE_REPO ?= $(HOME)/src/open-rattle-candidate
candidate-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)"
candidate-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --run

# Milestone 15: separate loader foundation; historical and candidate targets unchanged.
loader15-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --loader15
loader15-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --loader15 --run

# Milestone 16: exact-image direct-object target through the shared phase gate.
target16-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --target16
target16-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --target16 --run

# Milestone 17: owned physical frames and supervisor alias permissions.
memory17-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --memory17
memory17-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --memory17 --run

# Milestone 18: actual finite tick grants and proved interrupt classifier.
irq18-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --irq18
irq18-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --irq18 --run

# Milestone 19: early kernel W^X and proved boot record boundaries.
trust19-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --trust19
trust19-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --trust19 --run

# Milestone 20: dedicated persistent disk; prior profiles retain q35/no disk.
storage20-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --storage20
storage20-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --storage20 --run

# Milestone 21: explicit I/O capability and ATA protocol gate.
device21-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --device21
device21-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --device21 --run

# Milestone 22: bounded contract syscall ABI; same dedicated persistent disk.
sys22-build:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --sys22
sys22-run:
	python3 -E -B tools/candidate_build.py --repo "$(CANDIDATE_REPO)" --sys22 --run
