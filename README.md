# SHA-256 Core — Design & UVM Verification

An iterative SHA-256 compression core (FIPS 180-4) in SystemVerilog, verified with a UVM testbench containing an independent reference model.

## Design overview

- **Input**: one 512-bit *already padded* message block plus a `start` pulse.
- **Output**: 256-bit `digest`, with `done` pulsing when the result is ready and `busy` high during computation.
- **Architecture**: one compression round per clock — 64 rounds total. The 64-word message schedule is expanded combinationally from the input block and loaded on `start`; working variables `a`–`h` update each cycle; the final hash is the initial values plus the working variables.
- **Padding** (append `1`, zeros, then the 64-bit message length) is done before the block reaches the core — the testbench's `pad_message()` function shows how, for messages up to 55 bytes (single block).

## Project structure

```
rtl/sha256_core.sv    SHA-256 core RTL (SystemVerilog)
tb/sha256_if.sv       Interface + handshake assertion
tb/sha256_pkg.sv      UVM components + reference model + sequences
tb/top.sv             Clock/reset, DUT instantiation, run_test
sim/Makefile          VCS / Questa / Xcelium run targets
sim/filelist.f        Compile file list
```

## Testbench architecture

```
Sequence ──> Sequencer ──> Driver ──> DUT (SHA-256 core)
                                      │
Monitor (captures block at start, digest at done)
   │
   └──> Scoreboard (independent FIPS 180-4 reference model)
```

- **Driver** presents a block, pulses `start`, and waits for `done`.
- **Monitor** records the input block and the resulting digest.
- **Scoreboard** recomputes the expected digest with a reference model written directly from the specification and compares all 256 bits.
- **Directed tests** use known-answer vectors:
  - `SHA256("abc") = ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad`
  - `SHA256("")    = e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855`
- **Random tests**: 50 messages of random length (0–55 bytes) and content, correctly padded, each checked against the reference model.

## How to run

Requires a UVM-capable simulator (VCS, Questa, or Xcelium):

```bash
cd sim
make vcs      # or: make questa / make xrun
```

The scoreboard prints pass/fail digest counts at the end of the test.

## What was verified

- Known-answer vectors for `"abc"` and the empty message.
- Random single-block messages of varying lengths against the reference model.
- `start`/`busy`/`done` handshake behaviour (SVA: `done` only after a running operation).

## Key learning points

- SHA-256 message schedule, compression rounds, and padding rules.
- Iterative (one-round-per-cycle) hardware architecture vs. fully combinational.
- Writing an independent reference model for scoreboard checking.
- Known-answer testing combined with constrained-random testing.

## Test plan
Known-answer tests for empty string and abc, then 50 constrained-random messages checked against an independent reference model in the scoreboard.

## Verification Features
- Independent reference-model scoreboard, FIPS known-answer vectors (empty, "abc")
- 50 constrained-random tests, SVA busy/done handshake checks
- Functional coverage for block lengths and back-to-back hashing
- Padding, message schedule and 64 compression rounds verified end to end

## Notes
- Padding is done in the testbench (`pad_message()`), so the core takes one already-padded 512-bit block; messages up to 55 bytes fit in a single block.
