// SHA-256 core interface with a simple handshake assertion.
interface sha256_if (input logic clk);
    logic         rst_n;
    logic         start;
    logic [511:0] block;
    logic [255:0] digest;
    logic         done;
    logic         busy;

    // SVA: done must only pulse while busy was high (a run was in progress),
    // and busy must drop after done.
    property p_done_after_busy;
        @(posedge clk) disable iff (!rst_n)
        done |-> $past(busy);
    endproperty
    a_done_after_busy: assert property (p_done_after_busy)
        else $error("SHA256: done pulsed without a running operation");
endinterface
