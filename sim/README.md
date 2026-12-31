# Simulation tests

Each test compares the current code in `rtl/` with the version from git commit `5725381`,
using random inputs. They need Git Bash, Python 3 and ModelSim. Set `MODELSIM` if ModelSim is
not in `/c/intelFPGA/20.1/modelsim_ase/win32aloem`. The last line is `PASS` or `FAIL`.

| Test | Compares |
|---|---|
| `rsp/run.sh` | RSP results and cycle count, see [rsp/README.md](rsp/README.md) |
| `cpu/run.sh` | complete CPU in lockstep: all outputs, registers, COP0 and stalls in every clock cycle |
| `rdp_textile/run.sh` | texture coordinate clamp, wrap and mirror (`RDP_TexTile`) |

`cpu` and `rdp_textile` expect identical behavior in every cycle. A change that adds or removes
latency will fail them. To compare against a later version, set `REF` to its commit. To test
another copy of the sources, set `RTL` to its folder.

The CPU test uses random opcodes and memory that returns new random data for every read. It covers
interrupts, exceptions, TLB, caches and FPU, but not save states, real games or changes of the
clock ratio. The multiplier is replaced by a simple model, `cpu/cpu_mul_sim.vhd`.
