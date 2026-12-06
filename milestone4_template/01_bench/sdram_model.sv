// Behavioral protocol model for the controller's BL1 / CAS2 subset.
// Not a vendor model and not an analog/board timing validation.
`timescale 1ns/1ps
module sdram_model #(
    parameter bit ALLOW_UNINITIALIZED = 1'b0,
    parameter integer MIN_POWERUP = 10000,
    parameter integer MAX_REFRESH_GAP = 390
)(
    input wire clk, rstn, cke, cs_n, ras_n, cas_n, we_n,
    input wire [12:0] addr,
    input wire [1:0] ba,
    input wire ldqm, udqm,
    inout wire [15:0] dq,
    output integer read_commands, write_commands, refresh_commands
);
    logic [15:0] storage [int unsigned];
    bit [3:0] opened;
    logic [12:0] row [0:3];
    integer activated [0:3], precharged [0:3], written [0:3];
    integer cycle, last_refresh, refresh_until, init_refreshes;
    integer pending_delay;
    logic [15:0] pending_data, dq_data;
    logic dq_drive, configured;
    integer unsigned index;
    assign dq = dq_drive ? dq_data : 16'bz;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            opened = 0; configured = 0; cycle = 0;
            last_refresh = 0; refresh_until = 0; init_refreshes = 0;
            pending_delay = 0; dq_drive <= 0; dq_data <= 0;
            read_commands = 0; write_commands = 0; refresh_commands = 0;
            for (integer b=0; b<4; b++) begin
                activated[b] = -100; precharged[b] = -100; written[b] = -100;
            end
        end else begin
            cycle = cycle + 1;
            dq_drive <= #6ns 1'b0;
            if (pending_delay > 0) begin
                pending_delay = pending_delay - 1;
                if (pending_delay == 0) begin
                    dq_data <= #6ns pending_data;
                    dq_drive <= #6ns 1'b1;
                end
            end
            if (configured && cycle-last_refresh > MAX_REFRESH_GAP)
                $fatal(1, "SDRAM refresh overdue at cycle %0d",cycle);
            if (cke && !cs_n && {ras_n,cas_n,we_n} != 3'b111) begin
                if (cycle < refresh_until) $fatal(1,"tRFC violation");
                case ({ras_n,cas_n,we_n})
                    3'b010: begin // PRECHARGE
                        if (!configured && cycle < MIN_POWERUP)
                            $fatal(1,"Power-up wait too short");
                        for (integer b=0;b<4;b++) begin
                            if (addr[10] || b == int'(ba)) begin
                                if (opened[b] && cycle-activated[b] < 3) $fatal(1,"tRAS violation");
                                if (cycle-written[b] < 2) $fatal(1,"tWR violation");
                                opened[b] = 0; precharged[b] = cycle;
                            end
                        end
                    end
                    3'b001: begin // AUTO REFRESH
                        if (opened != 0) $fatal(1,"Refresh with row open");
                        for(integer b=0;b<4;b++)
                            if(cycle-precharged[b] < 2) $fatal(1,"tRP before refresh");
                        last_refresh = cycle;
                        refresh_until = cycle + 4;
                        refresh_commands = refresh_commands + 1;
                        if (!configured) init_refreshes = init_refreshes + 1;
                    end
                    3'b000: begin // LOAD MODE REGISTER
                        if (ba != 0 || addr[2:0] != 0 || addr[6:4] != 2 || addr[3] != 0)
                            $fatal(1,"Expected BL1 sequential CAS2");
                        if (init_refreshes < 8) $fatal(1,"Missing initialization refreshes");
                        configured = 1; last_refresh = cycle;
                    end
                    3'b011: begin // ACTIVE
                        if (!configured || opened[ba]) $fatal(1,"Invalid ACTIVE");
                        if (cycle-precharged[ba] < 2) $fatal(1,"tRP violation");
                        opened[ba] = 1; row[ba] = addr; activated[ba] = cycle;
                    end
                    3'b101, 3'b100: begin // READ / WRITE
                        if (!configured || !opened[ba]) $fatal(1,"Access without ACTIVE");
                        if (cycle-activated[ba] < 2) $fatal(1,"tRCD violation");
                        if (addr[10]) $fatal(1,"Model expects explicit PRECHARGE");
                        index = {7'b0,ba,row[ba],addr[9:0]};
                        if (we_n) begin
                            if (pending_delay != 0) $fatal(1,"Overlapping model read");
                            // Write-allocate refills may fetch untouched neighboring
                            // words. Model these deterministically; real SDRAM is
                            // undefined until software writes the relevant bytes.
                            if (!storage.exists(index)) begin
                                if (!ALLOW_UNINITIALIZED)
                                    $fatal(1,"Read of uninitialized SDRAM halfword %h",index);
                                pending_data = 16'b0;
                            end else pending_data = storage[index];
                            pending_delay = 2;
                            read_commands = read_commands + 1;
                        end else begin
                            if (!storage.exists(index)) storage[index] = 0;
                            if (!ldqm) storage[index][7:0] = dq[7:0];
                            if (!udqm) storage[index][15:8] = dq[15:8];
                            written[ba] = cycle;
                            write_commands = write_commands + 1;
                        end
                    end
                    default: $fatal(1,"Unsupported SDRAM command");
                endcase
            end
        end
    end
endmodule
