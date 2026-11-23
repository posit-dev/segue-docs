R_BATCH := R CMD BATCH --vanilla
STAMP   := date "+%Y-%m-%d %H:%M:%S"

# Simulation scripts (R results) and compare scripts (R vs. SAS)
BIN_PROP_R       := $(filter-out %_compare.R,$(wildcard comparisons-data/code/bpt_*.R))
NUM_RANK_R       := $(filter-out %_compare.R,$(wildcard comparisons-data/code/nrt_*.R))
CEN_SURV_R       := $(filter-out %_compare.R,$(wildcard comparisons-data/code/cst_*.R))
BIN_PROP_CMP_R   := $(wildcard comparisons-data/code/bpt_*_compare.R)
NUM_RANK_CMP_R   := $(wildcard comparisons-data/code/nrt_*_compare.R)
CEN_SURV_CMP_R   := $(wildcard comparisons-data/code/cst_*_compare.R)

BIN_PROP_OUT     := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(BIN_PROP_R))
NUM_RANK_OUT     := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(NUM_RANK_R))
CEN_SURV_OUT     := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(CEN_SURV_R))
BIN_PROP_CMP_OUT := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(BIN_PROP_CMP_R))
NUM_RANK_CMP_OUT := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(NUM_RANK_CMP_R))
CEN_SURV_CMP_OUT := $(patsubst comparisons-data/code/%.R,comparisons-data/results/%.Rout,$(CEN_SURV_CMP_R))
COMPARE_OUT      := $(BIN_PROP_CMP_OUT) $(NUM_RANK_CMP_OUT) $(CEN_SURV_CMP_OUT)

.PHONY: all bin_prop numeric_rank censored_survival compare clean

all: bin_prop numeric_rank censored_survival

bin_prop: $(BIN_PROP_OUT) $(BIN_PROP_CMP_OUT)

numeric_rank: $(NUM_RANK_OUT) $(NUM_RANK_CMP_OUT)

censored_survival: $(CEN_SURV_OUT) $(CEN_SURV_CMP_OUT)

compare: $(COMPARE_OUT)

# Write each .Rout straight to results/ so parallel (-j) jobs don't share a
# working-directory file; only timestamped messages are printed.
comparisons-data/results/%.Rout: comparisons-data/code/%.R
	@echo "$$($(STAMP)) starting $(<F)"
	@$(R_BATCH) $< $@ || { echo "$$($(STAMP)) FAILED $(<F) (see $@)"; exit 1; }
	@echo "$$($(STAMP)) finished $(<F)"

# Each compare step waits for its R simulation run. The SAS results are made
# outside of make, so they are prerequisites only when the file exists (a
# newer SAS file triggers a rerun; a missing one doesn't stop the build).
.SECONDEXPANSION:
$(COMPARE_OUT): comparisons-data/results/%_compare.Rout: comparisons-data/results/%.Rout $$(wildcard comparisons-data/results/$$*_sas.sas7bdat)

$(NUM_RANK_OUT): comparisons-data/code/sim_skewed_data.R
$(CEN_SURV_OUT): comparisons-data/code/sim_survial_types.R comparisons-data/code/tidy_survfit_times.R

clean:
	rm -f $(BIN_PROP_OUT) $(NUM_RANK_OUT) $(CEN_SURV_OUT) $(COMPARE_OUT)
