SHELL := /bin/bash
RTL := rtl/divider.v rtl/core.v rtl/soc.v
.PHONY: test waves synth clean
test:
	@mkdir -p results
	@set -eo pipefail; { for p in 0 1; do for c in 0 1; do \
	  iverilog -g2012 -s test -Ptest.P=$$p -Ptest.C=$$c -o sim $(RTL) tb/test.sv; \
	  for seed in 1 2 3 4 5 17; do python3 tb/generate.py $$seed; \
	    printf 'seed=%s ' $$seed; vvp sim; done; done; done; } | tee results/regression.log
waves:
	python3 tb/generate.py 17
	iverilog -g2012 -s test -o sim $(RTL) tb/test.sv
	vvp sim +waves
synth:
	@mkdir -p results
	python3 tb/generate.py 17
	yosys -p 'read_verilog $(RTL); synth -top soc -noabc; check -assert; stat' > results/synthesis.log
	tail -30 results/synthesis.log
clean:
	rm -f sim expected.txt program.hex wave.vcd
.PHONY: divide
divide:
	@mkdir -p results
	iverilog -g2012 -s division -o sim rtl/divider.v tb/division.sv
	set -o pipefail; vvp sim | tee results/division.log
