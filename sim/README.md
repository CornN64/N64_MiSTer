# Simulation tests

Each test compares the current code in `rtl/` with the version from git commit `5725381`,
using random inputs. They need Git Bash, Python 3 and ModelSim. Set `MODELSIM` if ModelSim is
not in `/c/intelFPGA/20.1/modelsim_ase/win32aloem`. The last line is `PASS` or `FAIL`.

| Test | Compares |
|---|---|
| `rsp/run.sh` | RSP results and cycle count, see [rsp/README.md](rsp/README.md) |
| `cpu/run.sh` | complete CPU in lockstep: all outputs, registers, COP0 and stalls in every clock cycle |
| `cpu/run_arch.sh` | CPU results only: every finished instruction, registers and memory writes, without the clock cycles |
| `cpu/run_fpu.sh` | FPU alone in lockstep, including rounding modes, exceptions, division and square root |
| `rdp/run.sh` | complete RDP with DDR3 and SDRAM arbiters: every memory write and the debug trace |
| `bus/run.sh` | CPU register accesses (`memorymux`), cartridge and 64DD DMA (`PI`), save state loading; order and data, not time |
| `vi/run.sh` | video output: `VI_filter` alone and the complete `VI_videoout` with random settings; picture content, one clock later is allowed |
| `rdp_textile/run.sh` | texture coordinate clamp, wrap and mirror (`RDP_TexTile`), only for versions with the same latency |

`cpu` and `rdp_textile` expect identical behavior in every cycle. A change that adds or removes
latency will fail them. `RDP_TexTile` now has other ports and more pipeline stages than the default
reference, so `rdp_textile/run.sh` does not work with it. Use `rdp/run.sh` for the current code. To compare against a later version, set `REF` to its commit. To test
another copy of the sources, set `RTL` to its folder.

The CPU test uses random opcodes and memory that returns new random data for every read. It covers
interrupts, exceptions, TLB, caches and FPU, but not save states, real games or changes of the
clock ratio. The multiplier is replaced by a simple model, `cpu/cpu_mul_sim.vhd`.

The CPU needs one more clock cycle than the reference when a slow instruction uses the result of the
instruction directly before it. `cpu/run.sh` adds only this wait cycle to the reference
(`cpu/add_wait.py`), and `cpu/run_arch.sh` compares with the unchanged reference. COP0 registers that
don't affect the CPU itself may change a few cycles earlier or one cycle later than in the reference.
Use `cpu/run_arch.sh` for changes that add or remove clock cycles. It has no interrupts, COUNT or
RANDOM, because these depend on time.

`FAST=true cpu/run.sh` runs the CPU test with 93.75/125/187.5 MHz instead of 62.5/93.75/125 MHz.

The RDP test runs random command lists (triangles, rectangles, loads, all cycle types, random modes)
with memories of random latency. It compares the order and content of all writes, not the time.
`python ../../first.py ref new <seeds>`, started in `sim/rdp/build/run`, shows the first command with a
different result. The test leaves out settings with a result that depends on the latency in the
reference too: palette together with YUV or 32 bit textures, random dither and noise (the random number is constant), the combined color as input
where there is no previous cycle, and texture loads while the field scissor is on.

`LOD=1 rdp/run.sh` uses moderate texture slopes and also compares the level of detail. `TLUT=1 rdp/run.sh`
draws mostly with a palette, often with different palettes in both cycles.

`FIELDLOAD=1 rdp/run.sh` checks that texture loads ignore the field scissor.

`vi/run.sh broken` puts known errors into a copy of the files and checks that each one is found.
