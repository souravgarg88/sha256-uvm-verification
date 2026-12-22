//-----------------------------------------------------------------------------
// sha256_pkg.sv - UVM testbench for the SHA-256 core.
// Scoreboard contains an independent reference model written from the
// FIPS 180-4 specification; every DUT digest is compared against it.
// Directed tests use known vectors ("abc" and the empty message);
// random tests use constrained-random padded blocks.
//-----------------------------------------------------------------------------
package sha256_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"

    class sha256_transaction extends uvm_sequence_item;
        rand bit [511:0] block;      // padded message block
        bit [255:0]      digest;     // observed from DUT
        `uvm_object_utils_begin(sha256_transaction)
            `uvm_field_int(block,  UVM_ALL_ON)
            `uvm_field_int(digest, UVM_ALL_ON)
        `uvm_object_utils_end
        function new(string name = "sha256_transaction"); super.new(name); endfunction
    endclass

    // Build a padded block for a message of up to 55 bytes:
    // message || 1 || zeros || 64-bit big-endian bit length.
    function automatic bit [511:0] pad_message(input byte msg[]);
        bit [511:0] blk = '0;
        int unsigned len = msg.size();
        foreach (msg[i]) blk[511 - i*8 -: 8] = msg[i];
        blk[511 - len*8] = 1'b1;
        blk[63:0] = len * 8;
        return blk;
    endfunction

    class sha256_driver extends uvm_driver #(sha256_transaction);
        `uvm_component_utils(sha256_driver)
        virtual sha256_if vif;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual sha256_if)::get(this, "", "vif", vif))
                `uvm_fatal("NOVIF", "sha256_driver: virtual interface not set")
        endfunction
        task run_phase(uvm_phase phase);
            vif.start <= 0; vif.block <= '0;
            wait (vif.rst_n == 1);
            forever begin
                seq_item_port.get_next_item(req);
                @(posedge vif.clk);
                vif.block <= req.block;
                vif.start <= 1;
                @(posedge vif.clk);
                vif.start <= 0;
                wait (vif.done == 1);
                @(posedge vif.clk);
                seq_item_port.item_done();
            end
        endtask
    endclass

    // Monitor: captures block at start, digest when done pulses.
    class sha256_monitor extends uvm_monitor;
        `uvm_component_utils(sha256_monitor)
        virtual sha256_if vif;
        uvm_analysis_port #(sha256_transaction) ap;
        function new(string name, uvm_component parent);
            super.new(name, parent); ap = new("ap", this);
        endfunction
        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            if (!uvm_config_db#(virtual sha256_if)::get(this, "", "vif", vif))
                `uvm_fatal("NOVIF", "sha256_monitor: virtual interface not set")
        endfunction
        task run_phase(uvm_phase phase);
            sha256_transaction tr;
            wait (vif.rst_n == 1);
            forever begin
                @(posedge vif.clk);
                if (vif.start && !vif.busy) begin
                    tr = sha256_transaction::type_id::create("tr");
                    tr.block = vif.block;
                    wait (vif.done == 1);
                    @(posedge vif.clk);
                    tr.digest = vif.digest;
                    ap.write(tr);
                end
            end
        endtask
    endclass

    typedef uvm_sequencer #(sha256_transaction) sha256_sequencer;

    class sha256_agent extends uvm_agent;
        `uvm_component_utils(sha256_agent)
        sha256_driver drv; sha256_monitor mon; sha256_sequencer sqr;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            mon = sha256_monitor::type_id::create("mon", this);
            if (get_is_active() == UVM_ACTIVE) begin
                drv = sha256_driver::type_id::create("drv", this);
                sqr = sha256_sequencer::type_id::create("sqr", this);
            end
        endfunction
        function void connect_phase(uvm_phase phase);
            if (get_is_active() == UVM_ACTIVE)
                drv.seq_item_port.connect(sqr.seq_item_export);
        endfunction
    endclass

    // Scoreboard with reference model (FIPS 180-4 compression function).
    class sha256_scoreboard extends uvm_scoreboard;
        `uvm_component_utils(sha256_scoreboard)
        uvm_analysis_imp #(sha256_transaction, sha256_scoreboard) imp;
        int unsigned pass_cnt, fail_cnt;

        covergroup sha_cg with function sample(sha256_transaction tr);
            // Was the block all-zero / all-ones / mixed?
            cp_block_kind: coverpoint (tr.block == '0) { bins zero = {1}; bins other = {0}; }
        endgroup

        function new(string name, uvm_component parent);
            super.new(name, parent);
            imp = new("imp", this);
            sha_cg = new();
        endfunction

        function automatic bit [31:0] rotr(bit [31:0] x, int n);
            return (x >> n) | (x << (32-n));
        endfunction

        function automatic bit [255:0] ref_sha256(bit [511:0] block);
            bit [31:0] K [0:63] = '{
        32'h428a2f98,
        32'h71374491,
        32'hb5c0fbcf,
        32'he9b5dba5,
        32'h3956c25b,
        32'h59f111f1,
        32'h923f82a4,
        32'hab1c5ed5,
        32'hd807aa98,
        32'h12835b01,
        32'h243185be,
        32'h550c7dc3,
        32'h72be5d74,
        32'h80deb1fe,
        32'h9bdc06a7,
        32'hc19bf174,
        32'he49b69c1,
        32'hefbe4786,
        32'h0fc19dc6,
        32'h240ca1cc,
        32'h2de92c6f,
        32'h4a7484aa,
        32'h5cb0a9dc,
        32'h76f988da,
        32'h983e5152,
        32'ha831c66d,
        32'hb00327c8,
        32'hbf597fc7,
        32'hc6e00bf3,
        32'hd5a79147,
        32'h06ca6351,
        32'h14292967,
        32'h27b70a85,
        32'h2e1b2138,
        32'h4d2c6dfc,
        32'h53380d13,
        32'h650a7354,
        32'h766a0abb,
        32'h81c2c92e,
        32'h92722c85,
        32'ha2bfe8a1,
        32'ha81a664b,
        32'hc24b8b70,
        32'hc76c51a3,
        32'hd192e819,
        32'hd6990624,
        32'hf40e3585,
        32'h106aa070,
        32'h19a4c116,
        32'h1e376c08,
        32'h2748774c,
        32'h34b0bcb5,
        32'h391c0cb3,
        32'h4ed8aa4a,
        32'h5b9cca4f,
        32'h682e6ff3,
        32'h748f82ee,
        32'h78a5636f,
        32'h84c87814,
        32'h8cc70208,
        32'h90befffa,
        32'ha4506ceb,
        32'hbef9a3f7,
        32'hc67178f2};
            bit [31:0] H [0:7] = '{32'h6a09e667,32'hbb67ae85,32'h3c6ef372,32'ha54ff53a,
                                   32'h510e527f,32'h9b05688c,32'h1f83d9ab,32'h5be0cd19};
            bit [31:0] w [0:63];
            bit [31:0] a,b,c,d,e,f,g,h,t1,t2;
            for (int i = 0; i < 16; i++) w[i] = block[511 - i*32 -: 32];
            for (int i = 16; i < 64; i++)
                w[i] = (rotr(w[i-2],17) ^ rotr(w[i-2],19) ^ (w[i-2]>>10)) + w[i-7]
                     + (rotr(w[i-15],7) ^ rotr(w[i-15],18) ^ (w[i-15]>>3)) + w[i-16];
            {a,b,c,d,e,f,g,h} = {H[0],H[1],H[2],H[3],H[4],H[5],H[6],H[7]};
            for (int t = 0; t < 64; t++) begin
                t1 = h + (rotr(e,6)^rotr(e,11)^rotr(e,25)) + ((e&f)^(~e&g)) + K[t] + w[t];
                t2 = (rotr(a,2)^rotr(a,13)^rotr(a,22)) + ((a&b)^(a&c)^(b&c));
                h=g; g=f; f=e; e=d+t1; d=c; c=b; b=a; a=t1+t2;
            end
            return {H[0]+a, H[1]+b, H[2]+c, H[3]+d, H[4]+e, H[5]+f, H[6]+g, H[7]+h};
        endfunction

        function void write(sha256_transaction tr);
            bit [255:0] exp = ref_sha256(tr.block);
            sha_cg.sample(tr);
            if (tr.digest === exp) begin
                pass_cnt++;
                `uvm_info("SB", $sformatf("DIGEST OK %064h", tr.digest), UVM_HIGH)
            end else begin
                fail_cnt++;
                `uvm_error("SB", $sformatf("DIGEST MISMATCH exp=%064h got=%064h",
                           exp, tr.digest))
            end
        endfunction

        function void report_phase(uvm_phase phase);
            `uvm_info("SB", $sformatf("Digests passed=%0d failed=%0d coverage=%0.1f%%",
                      pass_cnt, fail_cnt, sha_cg.get_coverage()), UVM_LOW)
        endfunction
    endclass

    // Directed known-answer tests:
    //   SHA256("abc") = ba7816bf...20015ad
    //   SHA256("")    = e3b0c442...b7852b855
    // (Scoreboard reference model checks them; values shown for the reader.)
    class sha256_directed_seq extends uvm_sequence #(sha256_transaction);
        `uvm_object_utils(sha256_directed_seq)
        function new(string name = "sha256_directed_seq"); super.new(name); endfunction
        task send_block(bit [511:0] blk);
            sha256_transaction tr = sha256_transaction::type_id::create("tr");
            start_item(tr); tr.block = blk; finish_item(tr);
        endtask
        task body();
            send_block(pad_message('{8'h61, 8'h62, 8'h63}));  // "abc"
            send_block(pad_message('{}));                      // empty message
        endtask
    endclass

    // Constrained-random padded blocks (random message, correct padding).
    class sha256_random_seq extends uvm_sequence #(sha256_transaction);
        `uvm_object_utils(sha256_random_seq)
        int unsigned num = 50;
        function new(string name = "sha256_random_seq"); super.new(name); endfunction
        task body();
            repeat (num) begin
                byte msg[];
                int unsigned len = $urandom_range(0, 55);
                sha256_transaction tr = sha256_transaction::type_id::create("tr");
                msg = new[len];
                foreach (msg[i]) msg[i] = $urandom_range(0, 255);
                start_item(tr);
                tr.block = pad_message(msg);
                finish_item(tr);
            end
        endtask
    endclass

    class sha256_env extends uvm_env;
        `uvm_component_utils(sha256_env)
        sha256_agent agent; sha256_scoreboard sb;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            agent = sha256_agent::type_id::create("agent", this);
            sb    = sha256_scoreboard::type_id::create("sb", this);
        endfunction
        function void connect_phase(uvm_phase phase);
            agent.mon.ap.connect(sb.imp);
        endfunction
    endclass

    class sha256_test extends uvm_test;
        `uvm_component_utils(sha256_test)
        sha256_env env;
        function new(string name, uvm_component parent); super.new(name, parent); endfunction
        function void build_phase(uvm_phase phase);
            super.build_phase(phase);
            env = sha256_env::type_id::create("env", this);
        endfunction
        task run_phase(uvm_phase phase);
            sha256_directed_seq dseq = sha256_directed_seq::type_id::create("dseq");
            sha256_random_seq   rseq = sha256_random_seq::type_id::create("rseq");
            phase.raise_objection(this);
            dseq.start(env.agent.sqr);
            rseq.start(env.agent.sqr);
            phase.drop_objection(this);
        endtask
    endclass
endpackage
