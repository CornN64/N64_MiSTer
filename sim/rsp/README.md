# RSP dual issue testbench

Runs random RSP programs on two cores side by side: the single issue RSP from before
dual issue (taken from git, commit `5725381`) and the RSP in `rtl/`.

For every program it compares:
- scalar registers, vector registers, accumulators and flags
- PC, register writes to SP/DP, and all DMEM writes in order
- the cycle count of the new core, against a model of the pairing and stall rules in `check.py`

## Running

Needs Git Bash, Python 3 and ModelSim. Set `MODELSIM` if ModelSim is not in
`/c/intelFPGA/20.1/modelsim_ase/win32aloem`.

    sim/rsp/run.sh [mode] [seed] [programs per shard] [shards]

Default is `fast 1 15 4`. One simulator runs per shard, all in parallel. The last line is
`PASS` or `FAIL`, and the exit code is 0 only for a pass.

| Mode | Memories |
|---|---|
| `fast` | simple RAM models, for normal use |
| `real` | the Altera RAM models used by the core, much slower |
| `x` | vector registers read as X for 15 ns after a write, to catch values that are read too early |

Other settings, as environment variables:
- `RTL`: folder with the RSP to test, instead of `rtl/`
- `REF`: commit to use as reference
- `RELATED=1`: vector operands that are equal, negated or differ by 1, and more compare instructions
- `NAME`: name of the build folder, needed to run several tests at the same time
- `DBG=1`: also write register, memory and vector logs. Then run `python ../../dbg.py 0` in
  `build/<mode>` to show the first difference in shard 0.

## Limits

- Not covered: DMA while the RSP runs, save states, real microcode.
- Programs that halt themselves with a write to SP_STATUS are compared without accumulators,
  flags and cycle count. The old core still partly executed the vector instruction after the halt.
  The new core may execute one more store at such a halt, and the test then ends with `FAIL`
  (for example `fast 6 20 4`). Registers and PC are the same.
- The model describes the rules of this core, not of a real N64. For example, there is no
  extra cycle for a taken branch.
- If the pairing or stall rules change, update `check.py`. Also check the multicycle path for
  the vector registers in `N64.sdc`, which depends on the stall rules.

## Files

- `tb.vhd`: testbench
- `gen.py`: program generator
- `check.py`: comparison and cycle model
- `dbg.py`: finds the first difference in vector operands, DMEM writes or scalar register writes
- `fast/`: RAM models. `RamMLABx.vhd` is the one for mode `x`
