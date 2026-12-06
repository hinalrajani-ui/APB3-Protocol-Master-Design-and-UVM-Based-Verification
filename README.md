# APB3 Master Design and UVM Verification

## Overview
An 8-bit APB3-style master design with IDLE, SETUP, and ACCESS states, verified using a SystemVerilog UVM testbench.

## Project files
- `apb3_master.v` — APB3 master RTL design.
- `apb_tb.sv` — SystemVerilog UVM testbench.

## Design
The master handles transfer requests, address and write-data signals, access control, wait-state handling through `PREADY`, and registered read-data capture.

## UVM testbench
Includes a sequence item, sequence, sequencer, driver, slave model, monitor, reference model, scoreboard, agent, environment, test, and top module. The sequence performs five write/read pairs.
