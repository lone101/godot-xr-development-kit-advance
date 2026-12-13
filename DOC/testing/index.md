# Testing — index

The kit's headless test bench: scenes in `tests/` that mount the player with a sample mannequin,
simulate the controllers and print `OK` or `FAIL` (KIT-05). It also tests `GXDKStaging`'s loading screen options (P4 and P5),
the desktop simulator (`GXDKDesktopSimulator`, KIT-07), two-stick walking (`GXDKWalkMovement`,
KIT-08), handles, the grab pose tool, the comfort vignette, physics sleep, the 2D panels rendered on change (KIT-52) and the core fixes. In
`tests/bench/` there are performance measurements, which are not tests: enabling physics by zones
(KIT-09) and the components' idle cost (fork issue #87, KIT-51).

| File | Contents | Read it if… |
|---|---|---|
| [test-bench.md](test-bench.md) | Where the tests are, how to run them (locally and in GitHub Actions), simulated time (`--fixed-fps 60`, KIT-45) and the `Bench` helpers, tests at once (`--jobs`) and the import cache (KIT-46), the tests with a window and a GPU (`--gpu`, KIT-54), what each one checks, results and what is left for the headset. | You are going to test a change without a headset, add a test, or a test depends on time. |
| [physics-zones-measurements.md](physics-zones-measurements.md) | Measured study (KIT-09): enabling the physics of grabbables by zones is not worth it with Jolt. Cost of sleeping and awake bodies, spikes of each variant, scale to the Quest, risks and how to repeat it with `tests/bench/`. | You want to freeze or disable objects to save CPU, or measure the cost of physics. |
| [models-and-licenses.md](models-and-licenses.md) | Origin, prompt, cost, processing and license of the sample mannequin, and the kit's license. | You are going to change or regenerate a sample model, or redistribute the kit. |
