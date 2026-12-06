// Design

module apb3_protocol (
input clk,
input reset_n,
input transfer,
input [7:0] addr,
input [7:0] wdata,
input write,
input pready,
input [7:0] prdata,        // [ADDED]

output reg pselx,
output reg penable,
output reg [7:0] paddr,
output reg [7:0] pwdata,
output reg pwrite,
output reg [7:0] rdata     // [ADDED]

);

parameter idle = 2'b00;
parameter setup = 2'b01;
parameter access = 2'b10;

reg [1:0] current_state, next_state;

always @(posedge clk or negedge reset_n)
begin
if (~reset_n)
current_state <= idle;
else
current_state <= next_state;
end

always @(*)
begin
case (current_state)

idle: begin
if (transfer)
next_state = setup;
else
next_state = idle;
end

setup: begin
next_state = access;
end

access: begin
if (pready)
if (transfer)
next_state = setup;
else
next_state = idle;
else
next_state = access;
end

default: next_state = idle;

endcase

end

always @(posedge clk or negedge reset_n)
begin
if (~reset_n)
begin
pselx <= 0;
penable <= 0;
paddr <= 0;
pwdata <= 0;
pwrite <= 0;
rdata <= 0;                // [ADDED]
end

else
begin
case (next_state)

idle: begin
pselx <= 1'b0;
penable <= 1'b0;
end

setup: begin
pselx <= 1'b1;
penable <= 1'b0;
paddr <= addr;
pwdata <= wdata;
pwrite <= write;
end

access: begin
pselx <= 1'b1;
penable <= 1'b1;
end

endcase


if ((current_state == access) && pready && !pwrite)
rdata <= prdata;

end

end

endmodule
