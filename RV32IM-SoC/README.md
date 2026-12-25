# RV32IM | Five-stage RISC-V SoC

**Verilog RTL** · **SystemVerilog verification** · **Python test generation** · **Yosys synthesis**

This 32-bit in-order processor lets you switch branch prediction and split L1 caches on and off, then measure each change against the same instruction stream. It includes a 32-step divider, memory-mapped peripherals and a self-checking simulation.

| Processor regression | Divider checks | Generic synthesis |
|:---:|:---:|:---:|
| [24 / 24 passed](results/regression.log) | [4,096 / 4,096 passed](results/division.log) | [0 structural problems](results/synthesis.log.gz) |

**Experiment** · With caches disabled, the predictor reduced incorrect conditional next-PC choices from **37 to 8** on seed 17. The same 853 instructions finished **58 cycles sooner**. The cache experiment below shows why a faster memory model can change the result.

[Core RTL](rtl/core.v) · [SoC integration](rtl/soc.v) · [Testbench](tb/test.sv) · [Waveform](results/seed17.vcd.gz) · [Results](#verification-evidence)

## Design scope

This AI-assisted standalone implementation follows the original project description. It targets RV32I integer operations and all eight M operations. The original pipelined RTL was unavailable. The tests cover selected behaviors and do not establish ISA certification.

## Run locally

Use Linux or WSL with Python 3, GNU Make, Bash, Icarus Verilog and Yosys. Tested with Icarus 12.0 and Yosys 0.52. Run commands sequentially from the project root. Each target reuses the same simulation files.

```sh
cd RV32IM-SoC
make test
make divide
make waves
make synth
gtkwave wave.vcd
```

The supplied program.hex is seed 17. Back up custom ROM images before running Make because the generator replaces this file. The clock period of 10 ns in the simulation is only a stimulus setting. Run all commands inside RV32IM-SoC.

## Data flow

 
```mermaid
flowchart LR
  P["16-entry BTB<br/>2-bit counters"] --> F["IF<br/>Fetch"]
  I["I-cache<br/>ROM"] --> F
  F --> D["ID<br/>Register file"] --> E["EX<br/>ALU · MUL · DIV"] --> M["MEM<br/>Load / store"] --> W["WB<br/>Writeback"]
  E -. redirect .-> F
  E -. train .-> P
  M -. forward .-> E
  W -. forward .-> E
  M --> B["D-cache &<br/>Lite-style bus"]
  B --> R["RAM"]
  B --> U["UART · GPIO · Timer"]
  classDef stage fill:#16334a,color:#fff,stroke:#50b7c5
  class F,D,E,M,W stage
```

* rtl/core.v implements stage valid bits, MEM and WB bypass paths, conservative load interlocks and EX redirects. A branch prediction mismatch discards both younger slots. A waiting data transfer freezes younger stages while WB drains. The controller retains forwarded values through stalls.
* rtl/divider.v performs 32 restoring steps on unsigned magnitudes and applies the sign at completion. Multiplication uses a combinational signed 33-bit by 33-bit expression.
* rtl/soc.v includes two 16-entry direct-mapped single-word caches. CACHE controls both. Data writes go through to RAM and update an existing line. Reads allocate. The internal AXI4-Lite-style interface uses independent AW/W acceptance, one outstanding request and implicit successful responses. No burst support, external AXI interface, error signaling or protocol certification.
* PREDICT=0 uses sequential fetch. PREDICT=1 trains on conditional branches. Counters count conditional next-PC mismatches only. Jumps redirect in EX.
* The core halts on EBREAK, ECALL, illegal instructions or misalignment. Restart by resetting. No privileged trap handler, timer interrupts, full CSR file or compressed instructions. Only read-only cycle and retired counter snapshots are provided via CSRRS with rs1=x0. Counters wrap at 32 bits. Retired excludes the stop instruction. FENCE acts as a no-op with serialized data transactions.

## Memory map

Separate instruction and data spaces, little endian. Reset is synchronous active high. PC starts at zero. Data RAM is uninitialized, so write before reading.

| Byte address | Access | Meaning |
|---|---|---|
| 0x0000–0x0fff | fetch | 1024-word program ROM |
| 0x0000–0x0fff | data | 4 KiB RAM |
| 0x1000 | R/W | GPIO output register |
| 0x1004 | R/W | UART busy bit on read, low byte transmitted on idle write |
| 0x1008 | R | cycle timer |

UART uses 8N1 and BAUD_DIV clocks per bit. Writes while busy are dropped. Unmapped data reads return zero. Unmapped writes are ignored.

## Verification evidence

The Python generator assembles the workload and computes expected PC, destination and value records. The SystemVerilog monitor checks each retiring instruction, x0, request stability through stalls, GPIO, UART framing and terminal EBREAK. It observes internal signals. This is directed and seeded arithmetic testing with a model specific to the generated sequences. It is not an independent full ISA simulator. Six seeds share the same control-flow and memory pattern.

| Seed 17 | Cycles through halt | Retired | Conditional mistakes / branches |
|---|---:|---:|---:|
| Sequential, caches off |3904|853|37 / 38|
| Prediction, caches off |3846|853|8 / 38|
| Sequential, caches on |4616|853|37 / 38|
| Prediction, caches on |4559|853|8 / 38|

For this workload the predictor saves 58 cycles with caches disabled. The cached run has 36 data read hits and 3 misses. The uncached instruction ROM is combinational, while each cold I-cache access costs a refill cycle. The long straight-line arithmetic section therefore penalizes caching. These numbers do not predict hardware speedup.

See results/regression.log for 24 full runs and results/division.log for 4096 separate signed/unsigned quotient and remainder comparisons including zero divisors and signed overflow. Inspect test.dut.cpu.pc, ix, interlock, memwait, divop, done, vw, wd, wb and test.dut.tx in GTKWave. The compressed waveform results/seed17.vcd.gz is from both options enabled.

Yosys generic synthesis uses the example ROM and maps memories to logic. The resulting cell counts are workload dependent and are unsuitable as FPGA utilization or ASIC area estimates. No FPGA implementation, physical timing, power analysis, Spike comparison, UVM coverage, formal proof or hardware bring-up has been performed.

## Further work

Test a realistic delayed external instruction memory, compare equal-capacity two-way caches, implement machine-mode interrupts and full AXI4 bursts, then run independent architectural tests and board-specific timing analysis. A target part, clocks and physical constraints are required for meaningful timing results.

## Saved artifacts

The two large files use gzip compression. Extract them with 7-Zip or run the following commands inside the project directory.

```sh
gzip -dc results/seed17.vcd.gz > wave.vcd
gzip -dc results/synthesis.log.gz | tail -40
```

The reference files program.hex and expected.txt correspond to seed 17. Running the test generator overwrites both. The archived logs describe the original local runs.
