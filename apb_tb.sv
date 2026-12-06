// APB3 UVM Testbench
interface apb_if(input bit clk);

    logic reset_n;

    logic [7:0] addr;
    logic [7:0] wdata;
    logic transfer;
    logic write;
    logic pready;
    logic [7:0] prdata;   // [ADDED] slave -> master read data
    logic pslverr;        // [NEW]
    logic [7:0] rdata;    // [ADDED] DUT registered read data

    logic [7:0] paddr;
    logic [7:0] pwdata;
    logic pwrite;
    logic pselx;
    logic penable;

endinterface


// Testbench classes and package

package apb_pkg;

    import uvm_pkg::*;
    `include "uvm_macros.svh"


    class apb_seq_item extends uvm_sequence_item;

        `uvm_object_utils(apb_seq_item)

        rand bit [7:0] addr;
        rand bit [7:0] wdata;
        rand bit write;
        bit [7:0] rdata;      // [ADDED]
        bit       pslverr;    // [NEW]
        bit [7:0] dut_rdata;  // [NEW]

        function new(string name = "apb_seq_item");
            super.new(name);
        endfunction

    endclass


    class apb_sequence extends uvm_sequence #(apb_seq_item);

        `uvm_object_utils(apb_sequence)

        function new(string name = "apb_sequence");
            super.new(name);
        endfunction

        task body();

            apb_seq_item wr_item;
            apb_seq_item rd_item;
            bit [7:0]    wr_addr;

            repeat(5)
            begin

                // ---- WRITE ----
                wr_item = apb_seq_item::type_id::create("wr_item");

                start_item(wr_item);

                if (!wr_item.randomize() with { write == 1'b1; })
                    `uvm_error("SEQ", "Write randomization failed")

                finish_item(wr_item);

                wr_addr = wr_item.addr;

                `uvm_info(get_type_name(),
                          $sformatf("WRITE done addr=%0h data=%0h",
                                    wr_item.addr, wr_item.wdata),
                          UVM_LOW)

                // ---- READ (same address) ----
                rd_item = apb_seq_item::type_id::create("rd_item");

                start_item(rd_item);

                if (!rd_item.randomize() with { write == 1'b0;
                                                addr  == wr_addr; })
                    `uvm_error("SEQ", "Read randomization failed")

                finish_item(rd_item);

                `uvm_info(get_type_name(),
                          $sformatf("READ done addr=%0h", rd_item.addr),
                          UVM_LOW)

            end

        endtask

    endclass


    class apb_sequencer extends uvm_sequencer #(apb_seq_item);

        `uvm_component_utils(apb_sequencer)

        function new(string name = "apb_sequencer",
                     uvm_component parent);
            super.new(name, parent);
        endfunction

    endclass


    class apb_driver extends uvm_driver #(apb_seq_item);

        `uvm_component_utils(apb_driver)

        virtual apb_if vif;

        uvm_analysis_port #(apb_seq_item) ap;

        function new(string name = "apb_driver",
                     uvm_component parent);
            super.new(name, parent);
            ap = new("ap", this);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            if (!uvm_config_db #(virtual apb_if)::get(
                this, "", "vif", vif))
                `uvm_fatal("DRIVER", "Virtual interface not found")
        endfunction

        task run_phase(uvm_phase phase);

            vif.transfer = 0;
            vif.addr = 0;
            vif.wdata = 0;
            vif.write = 0;

            wait(vif.reset_n === 1'b1);

            forever begin

                seq_item_port.get_next_item(req);

                @(negedge vif.clk);

                vif.addr = req.addr;
                vif.wdata = req.wdata;
                vif.write = req.write;
                vif.transfer = 1;

                @(negedge vif.clk);

                vif.transfer = 0;

                do begin
                    @(posedge vif.clk);
                end
                while (vif.pready !== 1'b1);

                ap.write(req);

                seq_item_port.item_done();

            end

        endtask

    endclass


    class slave_apb extends uvm_component;

        `uvm_component_utils(slave_apb)

        virtual apb_if vif;

        bit [7:0] memory [0:255];

        function new(string name = "slave_apb",
                     uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            if (!uvm_config_db #(virtual apb_if)::get(
                this, "", "vif", vif))
                `uvm_fatal("SLAVE", "Virtual interface not found")
        endfunction

        task run_phase(uvm_phase phase);

            vif.pready = 0;
            vif.prdata = 0;
            vif.pslverr = 0;              // [NEW]

            foreach(memory[i])
                memory[i] = 8'h00;

            wait(vif.reset_n === 1'b1);

            forever begin

                @(negedge vif.clk);

                if ((vif.pselx == 1'b1) &&
                    (vif.penable == 1'b1)) begin

                    if (vif.pwrite == 1'b1)
                        memory[vif.paddr] = vif.pwdata;
                    else
                        vif.prdata = memory[vif.paddr];

                    vif.pready = 1'b1;
                    vif.pslverr = 1'b0;   // [NEW]

                end

                else begin

                    vif.pready = 1'b0;
                    vif.prdata = 8'h00;
                    vif.pslverr = 1'b0;   // [NEW]

                end

            end

        endtask

    endclass


    class apb_monitor extends uvm_monitor;

        `uvm_component_utils(apb_monitor)

        virtual apb_if vif;

        uvm_analysis_port #(apb_seq_item) ap;

        function new(string name = "apb_monitor",
                     uvm_component parent);
            super.new(name, parent);
            ap = new("ap", this);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            if (!uvm_config_db #(virtual apb_if)::get(
                this, "", "vif", vif))
                `uvm_fatal("MONITOR", "Virtual interface not found")
        endfunction

        task run_phase(uvm_phase phase);

            apb_seq_item tr;

            wait(vif.reset_n === 1'b1);

            forever begin

                @(posedge vif.clk);

                if ((vif.pselx == 1'b1) &&
                    (vif.penable == 1'b1) &&
                    (vif.pready == 1'b1)) begin

                    tr = apb_seq_item::type_id::create("tr");

                    tr.addr  = vif.paddr;
                    tr.wdata = vif.pwdata;
                    tr.write = vif.pwrite;
                    tr.rdata = (vif.pwrite) ? 8'h00 : vif.prdata;

                    tr.pslverr = vif.pslverr;     // [NEW]
                    #1;                           // [NEW]
                    tr.dut_rdata = vif.rdata;     // [NEW]

                    ap.write(tr);

                end

            end

        endtask

    endclass


    class apb_agent extends uvm_agent;

        `uvm_component_utils(apb_agent)

        apb_sequencer seqr;
        apb_driver drv;
        apb_monitor mon;

        function new(string name = "apb_agent",
                     uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            seqr = apb_sequencer::type_id::create("seqr", this);
            drv = apb_driver::type_id::create("drv", this);
            mon = apb_monitor::type_id::create("mon", this);

        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);

            drv.seq_item_port.connect(seqr.seq_item_export);

        endfunction

    endclass


    class apb_reference_model extends uvm_component;

        `uvm_component_utils(apb_reference_model)

        uvm_analysis_imp #(apb_seq_item, apb_reference_model) request_port;

        uvm_analysis_port #(apb_seq_item) put_port;

        bit [7:0] memory [0:255];

        function new(string name = "apb_reference_model",
                     uvm_component parent);
            super.new(name, parent);

            request_port = new("request_port", this);
            put_port = new("put_port", this);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            foreach(memory[i])
                memory[i] = 8'h00;

        endfunction

        function void write(apb_seq_item tr);

            apb_seq_item expected;

            expected = apb_seq_item::type_id::create("expected");

            expected.addr  = tr.addr;
            expected.wdata = tr.wdata;
            expected.write = tr.write;

            if (tr.write == 1'b1) begin
                memory[tr.addr] = tr.wdata;
                expected.rdata  = 8'h00;
            end
            else
                expected.rdata  = memory[tr.addr];

            put_port.write(expected);

        endfunction

    endclass


    `uvm_analysis_imp_decl(_actual)
    `uvm_analysis_imp_decl(_expected)

    class apb_scoreboard extends uvm_scoreboard;

        `uvm_component_utils(apb_scoreboard)

        uvm_analysis_imp_actual #(apb_seq_item, apb_scoreboard) ap_port;

        uvm_analysis_imp_expected #(apb_seq_item, apb_scoreboard) get;

        apb_seq_item actual_queue[$];
        apb_seq_item expected_queue[$];

        int pass_count;
        int fail_count;
        int total_txns;

        function new(string name = "apb_scoreboard",
                     uvm_component parent);
            super.new(name, parent);

            ap_port = new("ap_port", this);
            get = new("get", this);

            pass_count = 0;
            fail_count = 0;
            total_txns = 0;
        endfunction

        function void write_actual(apb_seq_item tr);
            actual_queue.push_back(tr);
            compare_txns();
        endfunction

        function void write_expected(apb_seq_item tr);
            expected_queue.push_back(tr);
            compare_txns();
        endfunction

        function void compare_txns();

            apb_seq_item actual;
            apb_seq_item expected;

            while ((actual_queue.size() > 0) &&
                   (expected_queue.size() > 0)) begin

                actual = actual_queue.pop_front();
                expected = expected_queue.pop_front();

                total_txns++;

                if ((actual.addr == expected.addr) &&
                    (actual.wdata == expected.wdata) &&
                    (actual.write == expected.write) &&
                    ((actual.write == 1'b1) ||
                     (actual.rdata == expected.rdata))) begin

                    pass_count++;

                    `uvm_info("SB",
                        $sformatf("PASS %s addr=%0h wdata=%0h rdata=%0h dut_rdata=%0h pslverr=%0b",
                                  actual.write ? "WR" : "RD",
                                  actual.addr, actual.wdata,
                                  actual.rdata, actual.dut_rdata, actual.pslverr),
                        UVM_LOW)

                end

                else begin

                    fail_count++;

                    `uvm_error("SB",
                        $sformatf("FAIL addr=%0h exp_rdata=%0h act_rdata=%0h dut_rdata=%0h pslverr=%0b",
                                  actual.addr, expected.rdata, actual.rdata,
                                  actual.dut_rdata, actual.pslverr))

                end

            end

        endfunction

        function void report_phase(uvm_phase phase);
            super.report_phase(phase);

            `uvm_info("SB",
                $sformatf("TOTAL = %0d | PASS = %0d | FAIL = %0d",
                total_txns, pass_count, fail_count),
                UVM_LOW)

        endfunction

    endclass


    class apb_env extends uvm_env;

        `uvm_component_utils(apb_env)

        apb_agent agent;
        apb_reference_model rf;
        slave_apb sv;
        apb_scoreboard sb;

        function new(string name = "apb_env",
                     uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            agent = apb_agent::type_id::create("agent", this);
            rf = apb_reference_model::type_id::create("rf", this);
            sv = slave_apb::type_id::create("sv", this);
            sb = apb_scoreboard::type_id::create("sb", this);

        endfunction

        function void connect_phase(uvm_phase phase);
            super.connect_phase(phase);

            agent.drv.ap.connect(rf.request_port);

            agent.mon.ap.connect(sb.ap_port);

            rf.put_port.connect(sb.get);

        endfunction

    endclass


    class apb_test extends uvm_test;

        `uvm_component_utils(apb_test)

        apb_env env;

        function new(string name = "apb_test",
                     uvm_component parent);
            super.new(name, parent);
        endfunction

        function void build_phase(uvm_phase phase);
            super.build_phase(phase);

            env = apb_env::type_id::create("env", this);

        endfunction

        task run_phase(uvm_phase phase);

            apb_sequence seq;

            phase.raise_objection(this);

            seq = apb_sequence::type_id::create("seq");

            seq.start(env.agent.seqr);

            #100;   // let the last monitor/scoreboard writes finish

            phase.drop_objection(this);

        endtask

    endclass

endpackage


module apb_top;

    import uvm_pkg::*;
    import apb_pkg::*;

    bit clk = 0;

    always #5 clk = ~clk;

    apb_if intf(clk);

    initial begin

        intf.reset_n = 0;

        repeat(5)
            @(negedge clk);

        intf.reset_n = 1;

    end

    apb3_protocol dut(

        .clk(clk),
        .reset_n(intf.reset_n),

        .transfer(intf.transfer),
        .addr(intf.addr),
        .wdata(intf.wdata),
        .write(intf.write),

        .pready(intf.pready),
        .prdata(intf.prdata),
        .rdata(intf.rdata),

        .pselx(intf.pselx),
        .penable(intf.penable),
        .paddr(intf.paddr),
        .pwdata(intf.pwdata),
        .pwrite(intf.pwrite)

    );

    initial begin

        uvm_config_db #(virtual apb_if)::set(
            null, "*", "vif", intf
        );

        run_test("apb_test");

    end

endmodule
