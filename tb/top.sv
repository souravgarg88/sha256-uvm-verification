// Top: clock/reset, DUT, UVM test.
`timescale 1ns/1ps
import uvm_pkg::*;
`include "uvm_macros.svh"
import sha256_pkg::*;

module top;
    logic clk;
    initial clk = 0;
    always #5 clk = ~clk;              // 100 MHz

    sha256_if vif (.clk(clk));

    sha256_core dut (
        .clk    (clk),
        .rst_n  (vif.rst_n),
        .start  (vif.start),
        .block  (vif.block),
        .digest (vif.digest),
        .done   (vif.done),
        .busy   (vif.busy)
    );

    initial begin
        vif.rst_n = 0;
        repeat (5) @(posedge clk);
        vif.rst_n = 1;
    end

    initial begin
        uvm_config_db#(virtual sha256_if)::set(null, "*", "vif", vif);
        run_test("sha256_test");
    end
endmodule
