//-----------------------------------------------------------------------------
// sha256_core.sv
// Iterative SHA-256 compression core (FIPS 180-4).
// Input : one 512-bit *already padded* message block + start pulse.
// Output: 256-bit digest, done pulses when the result is ready.
// One compression round is executed per clock, so a block takes 64 cycles
// (plus load/final-add cycles). Padding (append 1, zeros, 64-bit length)
// is done by software / the testbench before the block is presented.
//-----------------------------------------------------------------------------
`timescale 1ns/1ps

module sha256_core (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         start,
    input  logic [511:0] block,
    output logic [255:0] digest,
    output logic         done,
    output logic         busy
);
    // Initial hash values: fractional parts of square roots of first 8 primes
    localparam logic [31:0] H0=32'h6a09e667, H1=32'hbb67ae85, H2=32'h3c6ef372,
                            H3=32'ha54ff53a, H4=32'h510e527f, H5=32'h9b05688c,
                            H6=32'h1f83d9ab, H7=32'h5be0cd19;

    logic [31:0] w [0:63];        // message schedule
    logic [31:0] a,b,c,d,e,f,g,h; // working variables
    logic [5:0]  round;
    logic        running;

    function automatic logic [31:0] rotr(input logic [31:0] x, input int n);
        return (x >> n) | (x << (32-n));
    endfunction
    function automatic logic [31:0] ch(input logic [31:0] x,y,z);
        return (x & y) ^ (~x & z);
    endfunction
    function automatic logic [31:0] maj(input logic [31:0] x,y,z);
        return (x & y) ^ (x & z) ^ (y & z);
    endfunction
    function automatic logic [31:0] big_s0(input logic [31:0] x);
        return rotr(x,2) ^ rotr(x,13) ^ rotr(x,22);
    endfunction
    function automatic logic [31:0] big_s1(input logic [31:0] x);
        return rotr(x,6) ^ rotr(x,11) ^ rotr(x,25);
    endfunction
    function automatic logic [31:0] small_s0(input logic [31:0] x);
        return rotr(x,7) ^ rotr(x,18) ^ (x >> 3);
    endfunction
    function automatic logic [31:0] small_s1(input logic [31:0] x);
        return rotr(x,17) ^ rotr(x,19) ^ (x >> 10);
    endfunction

    // Round constants K: fractional parts of cube roots of first 64 primes
    function automatic logic [31:0] k_const(input logic [5:0] t);
        case (t)
        6'd0: k_const = 32'h428a2f98;
        6'd1: k_const = 32'h71374491;
        6'd2: k_const = 32'hb5c0fbcf;
        6'd3: k_const = 32'he9b5dba5;
        6'd4: k_const = 32'h3956c25b;
        6'd5: k_const = 32'h59f111f1;
        6'd6: k_const = 32'h923f82a4;
        6'd7: k_const = 32'hab1c5ed5;
        6'd8: k_const = 32'hd807aa98;
        6'd9: k_const = 32'h12835b01;
        6'd10: k_const = 32'h243185be;
        6'd11: k_const = 32'h550c7dc3;
        6'd12: k_const = 32'h72be5d74;
        6'd13: k_const = 32'h80deb1fe;
        6'd14: k_const = 32'h9bdc06a7;
        6'd15: k_const = 32'hc19bf174;
        6'd16: k_const = 32'he49b69c1;
        6'd17: k_const = 32'hefbe4786;
        6'd18: k_const = 32'h0fc19dc6;
        6'd19: k_const = 32'h240ca1cc;
        6'd20: k_const = 32'h2de92c6f;
        6'd21: k_const = 32'h4a7484aa;
        6'd22: k_const = 32'h5cb0a9dc;
        6'd23: k_const = 32'h76f988da;
        6'd24: k_const = 32'h983e5152;
        6'd25: k_const = 32'ha831c66d;
        6'd26: k_const = 32'hb00327c8;
        6'd27: k_const = 32'hbf597fc7;
        6'd28: k_const = 32'hc6e00bf3;
        6'd29: k_const = 32'hd5a79147;
        6'd30: k_const = 32'h06ca6351;
        6'd31: k_const = 32'h14292967;
        6'd32: k_const = 32'h27b70a85;
        6'd33: k_const = 32'h2e1b2138;
        6'd34: k_const = 32'h4d2c6dfc;
        6'd35: k_const = 32'h53380d13;
        6'd36: k_const = 32'h650a7354;
        6'd37: k_const = 32'h766a0abb;
        6'd38: k_const = 32'h81c2c92e;
        6'd39: k_const = 32'h92722c85;
        6'd40: k_const = 32'ha2bfe8a1;
        6'd41: k_const = 32'ha81a664b;
        6'd42: k_const = 32'hc24b8b70;
        6'd43: k_const = 32'hc76c51a3;
        6'd44: k_const = 32'hd192e819;
        6'd45: k_const = 32'hd6990624;
        6'd46: k_const = 32'hf40e3585;
        6'd47: k_const = 32'h106aa070;
        6'd48: k_const = 32'h19a4c116;
        6'd49: k_const = 32'h1e376c08;
        6'd50: k_const = 32'h2748774c;
        6'd51: k_const = 32'h34b0bcb5;
        6'd52: k_const = 32'h391c0cb3;
        6'd53: k_const = 32'h4ed8aa4a;
        6'd54: k_const = 32'h5b9cca4f;
        6'd55: k_const = 32'h682e6ff3;
        6'd56: k_const = 32'h748f82ee;
        6'd57: k_const = 32'h78a5636f;
        6'd58: k_const = 32'h84c87814;
        6'd59: k_const = 32'h8cc70208;
        6'd60: k_const = 32'h90befffa;
        6'd61: k_const = 32'ha4506ceb;
        6'd62: k_const = 32'hbef9a3f7;
        6'd63: k_const = 32'hc67178f2;
            default: k_const = 32'h0;
        endcase
    endfunction

    logic [31:0] t1, t2;
    always_comb begin
        t1 = h + big_s1(e) + ch(e,f,g) + k_const(round) + w[round];
        t2 = big_s0(a) + maj(a,b,c);
    end

    // Message schedule expansion is combinational from the input block.
    // (It cannot be done with non-blocking assignments in the load cycle,
    // because w[i] depends on w[i-2] computed in the same cycle.)
    logic [31:0] w_exp [0:63];
    integer j;
    always_comb begin
        for (j = 0; j < 16; j++)
            w_exp[j] = block[511 - j*32 -: 32];
        for (j = 16; j < 64; j++)
            w_exp[j] = small_s1(w_exp[j-2]) + w_exp[j-7]
                     + small_s0(w_exp[j-15]) + w_exp[j-16];
    end

    integer i;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            running <= 0; done <= 0; busy <= 0; round <= 0; digest <= '0;
        end else begin
            done <= 0;
            if (start && !running) begin
                // Load the expanded message schedule
                for (i = 0; i < 64; i++)
                    w[i] <= w_exp[i];
                a<=H0; b<=H1; c<=H2; d<=H3; e<=H4; f<=H5; g<=H6; h<=H7;
                round <= 0; running <= 1; busy <= 1;
            end else if (running) begin
                h<=g; g<=f; f<=e; e<=d+t1; d<=c; c<=b; b<=a; a<=t1+t2;
                if (round == 6'd63) begin
                    // Final addition of working variables to initial hash
                    digest <= {H0+(t1+t2), H1+a, H2+b, H3+c,
                                H4+(d+t1), H5+e, H6+f, H7+g};
                    running <= 0; busy <= 0; done <= 1;
                end else begin
                    round <= round + 1;
                end
            end
        end
    end
endmodule
