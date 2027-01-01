# Test builds

This file lists the test builds made for this folder (the repository holds only some of them): what changed in each step, which builds run on
hardware, and how good their timing is. Files named `N64_YYYYMMDD.rbf` are the normal releases of
the core and are not covered here.

Last updated: 2027-01-01

## Which file to use

| Use | File |
|---|---|
| Fastest version, recommended | `N64_small133_place_s1.rbf` |
| Same clocks, before the size reduction | `N64_cpu133_s4.rbf` |
| CPU at 125 MHz | `N64_cpu125_r3_s1.rbf` |
| CPU at its original clock, faster RSP and RDP | `N64_fast93_pipe.rbf` |
| Original clocks, with RSP dual issue | `N64_timing.rbf` |

All versions faster than the original clocks run outside the timing limits that Quartus calculates.
They were tested on one board only, and another board or a warmer room can give a different result.

The project settings produce the recommended file (size setting, placement effort 4, seed 1). Quartus
stores the build date in the core, so a build made on another day is not identical and its timing
can differ by a few tenths of a ns.

## Overview

| Step | Files | Main, RSP, RDP | CPU | DDR3 | Size (ALMs) | Commit |
|---|---|---|---|---|---|---|
| Original | | 62.5 MHz | 93.75 MHz | 125 MHz | | `5725381` |
| 1. RSP dual issue | `N64_pairstat`, `N64_dualissue` | 62.5 | 93.75 | 125 | 38,755 | `662c41f` |
| 2. Timing improvements | `N64_timing` | 62.5 | 93.75 | 125 | 38,640 | `5cc2f3c` |
| 3. Faster clocks, first try | `N64_fast93_s*` | 93.75 | 125 | 187.5 | 39,296 | |
| 4. Longer RDP pipeline | `N64_fast93_pipe` | 93.75 | 93.75 | 187.5 | | `a420159` |
| 5. CPU at 125 MHz | `N64_cpu125_r*` | 93.75 | 125 | 187.5 | 39,858 | `7211d3b`, `772d497` |
| 6. CPU at 133 MHz | `N64_cpu133_s*` | 100 | 133.33 | 200 | 39,389 | `8cb616d` |
| 7. Smaller design | `N64_small133_*` | 100 | 133.33 | 200 | 32,856 | `15852c4` |
| 8. CPU path changes | `N64_small133b_*` | 100 | 133.33 | 200 | 33,618 | dropped |

The FPGA has 41,910 ALMs. The SDRAM runs at the main clock with a shifted phase.

## File names

- `r0` to `r3`: round of changes at 125 MHz.
- `s0` to `s6`: fitter seed. Builds that differ only in the seed have the same logic but a different
  placement, so only their timing differs.
- `bal`, `area`, `speed`: Quartus optimization technique (balanced, size or speed). Builds without
  one of these names use speed.
- `place`: like `area`, but with the Quartus placement effort multiplier at 4 instead of 1.

## What changed in each step

### 1. RSP dual issue

- `N64_pairstat` only counts how many RSP instructions could run in pairs. It is not faster.
- `N64_dualissue` runs one scalar and one vector instruction in the same clock cycle, with the
  pairing rules of the real RSP.
- The instruction memory is split into two banks, and the vector registers are written twice per
  clock cycle.
- Random test programs need about 15 % fewer RSP clock cycles. The gain in games was not measured.

### 2. Timing improvements

- The address registers for CPU exceptions no longer wait for the slow overflow and trap checks.
- The RDP texture coordinate calculation is shorter.
- The results are the same in every clock cycle.
- Counters that depend on the clock can now be set for other frequencies.

### 3. Faster clocks, first try

- Same logic ideas as step 2 with a new PLL setting. The timing was far off, and the builds ran only
  for a short time.

### 4. Longer RDP pipeline

- More pipeline steps in the RDP (texture, color combiner, blender, rasterizer) and changes in
  the RSP, VI, PI and memory arbiters, so that they can run at 93.75 MHz.
- The CPU went back to 93.75 MHz to test the other parts alone.

### 5. CPU at 125 MHz

- Slow operations (branches, shifts, memory addresses, multiply, divide, traps) wait one clock cycle
  if they need the result of the instruction directly before. Simple calculations do not wait.
- Round 0 is an early build without this wait cycle and with fewer RDP pipeline steps. Round 1 added it.
- Rounds 2 and 3 shortened the paths for reset, cache misses, exceptions and the FPU.

### 6. CPU at 133 MHz

- Only the clocks changed: PLL 100 / 133.33 / 200 MHz, SDRAM 100 MHz with 270 degree phase shift.
- The CPU COUNT register keeps its original speed, so games still measure time correctly.

### 7. Smaller design

All features are still there, including 64DD. The results of each block were compared with the
version before in simulation.

| Block, built alone | Before | After | How |
|---|---|---|---|
| RDP | 8,711 ALMs | 6,937 ALMs | one texture pipeline instead of two sets of registers, shared adders in the rasterizer, simpler command decoding |
| RSP | 6,054 ALMs | 4,656 ALMs | vector registers use half the memory blocks, shared adders and logic, smaller byte rotation |
| PI with 64DD | 2,210 ALMs | 1,717 ALMs | one adder for each address and counter, shared address decoding |
| VI | 2,554 ALMs | 2,268 ALMs | tables moved to block RAM, one text generator for both overlays |
| FPU | 3,528 ALUTs | 2,076 ALUTs | one unit for division and square root, shared adder, shifter and rounding |

The instruction cache tags are also 2 bits shorter. The complete design went from 94 % to 78 % of
the FPGA. The main clock gained about 1 ns of timing margin, the CPU did not.

### 8. CPU path changes

- The ALU result is selected in fewer steps.
- The choice between cached and uncached load data comes directly from a register.
- The address registers for exceptions are written one clock cycle later.

This step did not help and is not part of the source. With the size setting, all four seeds have worse CPU timing than without it:
-4.35 ns instead of -3.80 ns on average.

## All builds

Slack is the timing margin in ns in the worst case of Quartus. Values closer to zero, or positive, are
better. Compare slack only between builds with the same clocks.

| File | Result on hardware | CPU | Main | DDR3 | Hold |
|---|---|---|---|---|---|
| `N64_pairstat` | runs | -2.12 | -0.88 | +0.22 | +0.16 |
| `N64_dualissue` | runs | -1.97 | -1.25 | -0.15 | +0.18 |
| `N64_timing` | runs | -1.86 | -0.35 | +0.18 | +0.20 |
| `N64_fast93_s0` | not stable | -4.07 | -5.41 | -2.54 | +0.01 |
| `N64_fast93_s1` | not stable | -4.60 | -6.56 | -2.56 | +0.18 |
| `N64_fast93_s3` | not stable | -4.05 | -5.83 | -2.45 | -0.04 |
| `N64_fast93_pipe` | runs | | -1.75 | | |
| `N64_cpu125_r0_s0` | runs | -3.85 | -4.12 | -1.53 | -0.39 |
| `N64_cpu125_r1_s0` | runs | -3.71 | -2.33 | -1.38 | +0.19 |
| `N64_cpu125_r2_s0` | **fails** | -4.29 | -1.81 | -1.43 | +0.10 |
| `N64_cpu125_r2_s2` | runs | -3.46 | -2.34 | -0.88 | -0.14 |
| `N64_cpu125_r3_s0` | runs, seems stable | -3.89 | -2.26 | -0.97 | +0.15 |
| `N64_cpu125_r3_s1` | runs, seems stable | -3.46 | -2.01 | -1.68 | -0.19 |
| `N64_cpu125_r3_s2` | runs, seems stable | -3.42 | -2.53 | -1.67 | -1.14 |
| `N64_cpu133_s0` | no result | -4.60 | -2.51 | -1.65 | +0.15 |
| `N64_cpu133_s1` | no result | -4.25 | -2.42 | -1.29 | +0.03 |
| `N64_cpu133_s2` | no result | -3.88 | -3.55 | -2.38 | -0.01 |
| `N64_cpu133_s4` | runs, seems stable | -3.62 | -2.75 | -1.36 | +0.14 |
| `N64_small133_bal_s4` | runs | -3.84 | -1.45 | -1.05 | +0.17 |
| `N64_small133_area_s4` | runs | -3.66 | -1.58 | -1.81 | +0.13 |
| `N64_small133_area_s1` | runs | -3.75 | -1.82 | -1.57 | +0.15 |
| `N64_small133_place_s1` | runs | -3.47 | -1.89 | -2.20 | +0.14 |
| `N64_small133_place_s6` | runs | -3.30 | -2.06 | -2.40 | +0.02 |
| `N64_small133b_speed_s0` | not tested | -3.44 | -2.67 | -1.98 | +0.19 |
| `N64_small133b_speed_s4` | not tested | -3.84 | -1.83 | -1.18 | +0.22 |

At 133 MHz, the test board is expected to fail at a CPU slack of about -3.85 to -4.0 ns. This is an
estimate from the one build that failed at 125 MHz.

## Known limits

- If an RSP program halts itself, one more store may be executed than with single issue. This affects
  all builds since step 1. Registers and program counter are the same.
- Not covered by the simulations: real games, loading a real save state, and writes from the VI to the
  framebuffer.

The simulation tests are described in [sim/README.md](../sim/README.md).
