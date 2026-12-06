// Test-only end-to-end checker: CPU DMEM request -> two physical x16 commands
// -> ACK -> bus acceptance. MMIO must never enter the SDRAM controller.
`timescale 1ns/1ps
module sdram_path_checker (
    input wire clk, rstn, init_done,
    input wire cpu_read, cpu_write,
    input wire [31:0] cpu_addr, cpu_wdata,
    input wire [3:0] cpu_bmsk,
    input wire cpu_enable, accepted_read, accepted_write,
    input wire request, ack, write_request,
    input wire [31:0] address, write_data,
    input wire [3:0] byte_mask,
    input wire sdclk, cs_n, ras_n, cas_n, we_n,
    input wire [12:0] sdaddr,
    input wire [1:0] bank,
    input wire [15:0] dq,
    input wire ldqm, udqm,
    output integer completed_loads, completed_stores
);
    bit pending;
    bit saved_write;
    logic [31:0] saved_address, saved_data;
    logic [3:0] saved_mask;
    integer read_commands, write_commands, start_reads, start_writes;
    integer half_index;
    wire selected = cpu_addr[31:14] == 18'h21000;
    wire memory_operation = selected && (cpu_read || cpu_write);

    always @(posedge clk or negedge rstn) begin
        if(!rstn) begin
            pending=0; completed_loads=0; completed_stores=0;
            saved_write=0; saved_address=0; saved_data=0; saved_mask=0;
            start_reads=0; start_writes=0;
        end else begin
            if(request !== (init_done && memory_operation))
                $fatal(1,"CPU DMEM request bypassed SDRAM or MMIO entered SDRAM");
            if(accepted_read !== (cpu_read && selected && cpu_enable) ||
               accepted_write !== (cpu_write && selected && cpu_enable))
                $fatal(1,"DMEM acceptance does not match CPU request");
            if(memory_operation && !ack && cpu_enable)
                $fatal(1,"CPU advanced without SDRAM ACK");
            if((accepted_read || accepted_write) && (!request || !ack || !pending))
                $fatal(1,"DMEM accepted outside completed SDRAM transaction");
            if(request && !pending) begin
                if(ack) $fatal(1,"Unexpected immediate/stale SDRAM ACK");
                pending=1;
                saved_address=address; saved_data=write_data;
                saved_mask=byte_mask; saved_write=write_request;
                start_reads=read_commands; start_writes=write_commands;
            end
            if(pending) begin
                if(!request || address!==saved_address || write_data!==saved_data ||
                   byte_mask!==saved_mask || write_request!==saved_write)
                    $fatal(1,"SDRAM request changed before ACK");
                if(address !== cpu_addr-32'h84000000 || write_data!==cpu_wdata ||
                   byte_mask!==cpu_bmsk || write_request!==cpu_write)
                    $fatal(1,"CPU payload differs from SDRAM request payload");
            end
            if(ack) begin
                if(!pending || !cpu_enable) $fatal(1,"ACK without pending CPU request");
                if(saved_write) begin
                    if(write_commands-start_writes!=2 || read_commands!=start_reads)
                        $fatal(1,"Store ACK without exactly two physical SDRAM WRITE commands");
                    completed_stores++;
                end else begin
                    if(read_commands-start_reads!=2 || write_commands!=start_writes)
                        $fatal(1,"Load ACK without exactly two physical SDRAM READ commands");
                    completed_loads++;
                end
                pending=0;
            end
        end
    end

    always @(posedge sdclk or negedge rstn) begin
        if(!rstn) begin read_commands=0; write_commands=0; end
        else if(!cs_n) begin
            if({ras_n,cas_n,we_n}==3'b011) begin
                if(!pending || bank!==saved_address[25:24] || sdaddr!==saved_address[23:11])
                    $fatal(1,"Physical SDRAM ACTIVE address differs from CPU request");
            end
            if({ras_n,cas_n,we_n}==3'b101 || {ras_n,cas_n,we_n}==3'b100) begin
                if(!pending) $fatal(1,"SDRAM data command without CPU request");
                half_index=(read_commands-start_reads)+(write_commands-start_writes);
                if(half_index>1 || bank!==saved_address[25:24] ||
                   sdaddr[9:0]!=={saved_address[10:2],1'(half_index)} || sdaddr[10])
                    $fatal(1,"Physical SDRAM column differs from CPU halfword address");
                if(saved_write !== !we_n) $fatal(1,"CPU load/store direction differs from SDRAM command");
                if(!we_n) begin
                    if(dq !== (half_index==0 ? saved_data[15:0] : saved_data[31:16]) ||
                       {udqm,ldqm} !== ~(half_index==0 ? saved_mask[1:0] : saved_mask[3:2]))
                        $fatal(1,"SDRAM write data/byte mask differs from CPU store");
                    write_commands++;
                end else read_commands++;
            end
        end
    end
endmodule
