## How it works

VibraCore-X is a compact two-bin digital Goertzel spectral analyzer. Each window contains 24 signed 8-bit samples in two's complement, serialized MSB first. The two recurrences use coefficients +1 and -1, targeting fs/6 and fs/3, where fs is the external sampling rate. A shared 13-bit arithmetic unit handles both recurrences, four signed shift-and-add products (12 cycles each), and split-word accumulation. The exact identity P = s1^2 + s2*(s2 - c*s1) reduces multiplication count. Internal states are 12 bits and energy results are 22 bits, sufficient for the 24 signed-byte samples; the external 28-bit result words are zero-extended. DONE retains the original 84-cycle interface latency. An 8-bit absolute peak is also reported.

The core can be used for tone recognition, frequency-shift keying experiments, machinery vibration analysis and instrumentation. It analyzes only the two selected bins. For example, fs=360 Hz selects 60 and 120 Hz; fs=6000 Hz selects 1 and 2 kHz. The alarm is a fixed spectral threshold in digital counts squared, not a physical damage diagnosis.

## How to test

- Provide a clock (target: 1 MHz). Hold rst_n low for at least one rising edge, then release it.
- Pulse ui[2] (START) for one rising edge. READY (uo[4]) goes high.
- On each rising edge with ui[1] (VALID) high, send one bit on ui[0] (DATA). Send all 24 samples, MSB first. VALID may be low between bits. Keep START and NEXT low during acquisition.
- After 192 accepted bits, READY goes low. After 84 more rising edges, DONE (uo[5]) goes high.
- Read uo[3:0] before pulsing ui[3] (NEXT). Each NEXT rising edge advances one result nibble. Read 16 nibbles, least significant nibble first: seven for P_A, seven for P_B and two for absolute peak. The index wraps after nibble 15.
- ALARM (uo[6]) is high when max(P_A,P_B) >= 16384. DOM (uo[7]) is high if P_B > P_A; ties return zero. These flags are valid when DONE is high.
- START restarts any operation. Reset returns the core to idle.

Example: transmit [0,64,64,0,-64,-64] repeated four times. Expect P_A=786432, P_B=0, peak=64, ALARM=1, DOM=0. Transmit [0,64,-64] repeated eight times for P_A=0, P_B=786432, peak=64, ALARM=1, DOM=1. All-zero samples yield zero energies, peak and alarm.

The cocotb testbench checks 86 windows against a direct DFT reference, including fixed patterns, signed extrema, random inputs, pauses and reset/restart behavior. It checks the result latency and full nibble readout.

## External hardware

A host MCU or FPGA supplies clock, reset and uniformly sampled digital input data and reads the results. For physical signals, an external ADC or digital sensor is required; use compatible logic voltages, common ground and appropriate antialiasing. No analog circuitry is integrated. Unused dedicated inputs can be tied low; all bidirectional pins are left as inputs.
