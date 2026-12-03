R_BATCH := R CMD BATCH --vanilla
STAMP   := date "+%Y-%m-%d %H:%M:%S"

# SAS programs run on SAS Viya through vsub (https://github.com/michaelmayer2/vsub).
# Either activate its virtual environment before calling make, or point VSUB at
# the executable, e.g. `make sas VSUB=/path/to/vsub/.venv/bin/vsub`. The Viya
# URL and tokens live in vsub's own config (~/.config/vsub), not in this repo.
VSUB ?= vsub

# Simulation scripts (R results) and compare scripts (R vs. SAS)
BIN_PROP_R       := $(filter-out %_compare.R,$(wildcard comparisons-data/code/bpt_*.R))
NUM_RANK_R       := $(filter-out %_compare.R,$(wildcard comparisons-data/code/nrt_*.R))
BIN_PROP_CMP_R   := $(wildcard comparisons-data/code/bpt_*_compare.R)
NUM_RANK_CMP_R   := $(wildcard comparisons-data/code/nrt_*_compare.R)

BIN_PROP_OUT     := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(BIN_PROP_R))
NUM_RANK_OUT     := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(NUM_RANK_R))
BIN_PROP_CMP_OUT := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(BIN_PROP_CMP_R))
NUM_RANK_CMP_OUT := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(NUM_RANK_CMP_R))
ROUNDING_OUT     := comparisons-data/results/rounding_r.Rout
ROUNDING_CMP_OUT := comparisons-data/results/rounding_compare.Rout
COMPARE_OUT      := $(BIN_PROP_CMP_OUT) $(NUM_RANK_CMP_OUT) $(ROUNDING_CMP_OUT)

SAS_SRC          := $(wildcard comparisons-data/code/*.sas)
SAS_LOG          := $(patsubst comparisons-data/code/%.sas,comparisons-data/results/%.log,$(SAS_SRC))

.PHONY: all bin_prop numeric_rank rounding sas compare clean clean-sas

all: sas bin_prop numeric_rank rounding

bin_prop: $(BIN_PROP_OUT) $(BIN_PROP_CMP_OUT)

numeric_rank: $(NUM_RANK_OUT) $(NUM_RANK_CMP_OUT)

# No R script reads rounding_segue_sas; it is listed so the SAS run happens.
rounding: $(ROUNDING_OUT) $(ROUNDING_CMP_OUT) comparisons-data/results/rounding_segue_sas.log

sas: $(SAS_LOG)

compare: $(COMPARE_OUT)

# Write each .Rout straight to results/ so parallel (-j) jobs don't share a
# working-directory file; only timestamped messages are printed.
comparisons-data/results/%.Rout: comparisons-data/code/%.R
	@echo "$$($(STAMP)) starting $(<F)"
	@$(R_BATCH) $< $@ || { echo "$$($(STAMP)) FAILED $(<F) (see $@)"; exit 1; }
	@echo "$$($(STAMP)) finished $(<F)"

# Viya shares no filesystem with this machine, so each program writes its
# results to the `res` library (an alias of WORK) and vsub downloads every
# res.* data set into results/ before the session ends. The download list is
# read from the program so it can't drift. The log is the target; the
# .sas7bdat files are side effects of the same run. vsub exits with 1 for SAS
# warnings (accepted), 2 for SAS errors and 3 for connection/config errors.
comparisons-data/results/%.log: comparisons-data/code/%.sas
	@echo "$$($(STAMP)) starting $(<F)"
	@$(VSUB) run $< -o $(@D) \
	  $$(grep -oE '\bres\.[A-Za-z0-9_]+' $< | sort -u | sed 's/^/--down /'); \
	rc=$$?; \
	if [ $$rc -eq 1 ]; then \
	  echo "$$($(STAMP)) WARNINGS in $(<F) (see $@)"; \
	elif [ $$rc -ne 0 ]; then \
	  echo "$$($(STAMP)) FAILED $(<F) with vsub exit code $$rc (see $@)"; \
	  rm -f $@; exit 1; \
	fi
	@echo "$$($(STAMP)) finished $(<F)"

# Each compare step waits for its R simulation run and its SAS run.
$(filter-out %/bpt_exact_sas_compare.Rout %/rounding_compare.Rout,$(COMPARE_OUT)): comparisons-data/results/%_compare.Rout: comparisons-data/results/%.Rout comparisons-data/results/%_sas.log

# These stems already end in _sas or name the R run differently.
comparisons-data/results/bpt_exact_sas_compare.Rout: comparisons-data/results/bpt_exact_sas.Rout comparisons-data/results/bpt_exact_sas.log
$(ROUNDING_CMP_OUT): $(ROUNDING_OUT) comparisons-data/results/rounding_sas.log

$(NUM_RANK_OUT): comparisons-data/code/sim_skewed_data.R
$(ROUNDING_OUT) $(ROUNDING_CMP_OUT): comparisons-data/code/rounding_helpers.R

# SAS outputs need Viya access to rebuild, so `clean` leaves them alone.
clean:
	rm -f $(BIN_PROP_OUT) $(NUM_RANK_OUT) $(ROUNDING_OUT) $(COMPARE_OUT)

clean-sas:
	rm -f $(SAS_LOG)
