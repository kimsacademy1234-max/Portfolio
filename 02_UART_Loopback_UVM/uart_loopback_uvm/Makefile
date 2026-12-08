# ============================================================
#  UART Loopback + ASCII Decoder UVM Simulation Makefile
#  Usage:
#    make comp
#    make run TEST=uart_normal_test
#    make run_all
#    make cov_report
#    make verdi
#    make clean
# ============================================================

TEST     ?= uart_normal_test
SEED     ?= 1
LOG_DIR  ?= log
SIMV     ?= simv
COV_OPTS ?= -cm line+cond+fsm+tgl+branch+assert

VCS_FLAGS := -full64 -sverilog -ntb_opts uvm-1.2 -timescale=1ns/1ps \
             -debug_access+all -kdb -lca $(COV_OPTS) \
             -f filelist.f -top tb_uart -o $(SIMV)

SIM_FLAGS := $(COV_OPTS) +UVM_TESTNAME=$(TEST) +ntb_random_seed=$(SEED)

ALL_TESTS := base_uart_test uart_normal_test uart_fast_test uart_slow_test uart_burst_test

.PHONY: all comp run run_all cov_report verdi clean

all: comp run

comp:
	vcs $(VCS_FLAGS) -l comp.log

run: $(SIMV)
	mkdir -p $(LOG_DIR)
	./$(SIMV) $(SIM_FLAGS) -l $(LOG_DIR)/$(TEST).log

run_all: comp
	mkdir -p $(LOG_DIR)
	@for t in $(ALL_TESTS); do \
		echo "=== Running $$t ==="; \
		./$(SIMV) $(COV_OPTS) +UVM_TESTNAME=$$t +ntb_random_seed=$(SEED) -l $(LOG_DIR)/$$t.log; \
	done

cov_report:
	urg -dir $(SIMV).vdb -report urgReport

verdi:
	verdi -dbdir $(SIMV).daidir -ssf novas.fsdb &

clean:
	rm -rf $(SIMV) $(SIMV).daidir $(SIMV).vdb csrc ucli.key \
	       novas.fsdb novas.rc novas.conf verdiLog urgReport comp.log
