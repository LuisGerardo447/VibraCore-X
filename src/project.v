/* SPDX-License-Identifier: Apache-2.0 */
`default_nettype none
module tt_um_luisgerardo447_vibracore_x (
    input wire [7:0] ui_in, output wire [7:0] uo_out,
    input wire [7:0] uio_in, output wire [7:0] uio_out,
    output wire [7:0] uio_oe, input wire ena, clk, rst_n
);
    // ui[0] DATA, ui[1] VALID, ui[2] START, ui[3] NEXT.
    localparam IDLE=3'd0, COLLECT=3'd1, PREP=3'd2, MUL=3'd3, DONE=3'd4;
    reg [2:0] state;
    reg [7:0] shift;
    reg [2:0] bit_count;
    reg [4:0] sample_count;
    reg signed [12:0] a1,a2,b1,b2;
    reg [7:0] peak;
    reg [2:0] op;
    reg [3:0] mul_count, read_idx;
    reg [25:0] multiplicand, accum;
    reg [12:0] multiplier;
    reg [27:0] p_a,p_b;
    wire [7:0] byte_in = {shift[6:0],ui_in[0]};
    wire signed [12:0] x = {{5{byte_in[7]}},byte_in};
    wire [7:0] abs_x = byte_in[7] ? (~byte_in + 8'd1) : byte_in;
    function [12:0] mag;
        input signed [12:0] v;
        begin mag = v[12] ? (~v + 13'd1) : v; end
    endfunction
    wire [12:0] ma = mag(a1), na = mag(a2), mb = mag(b1), nb = mag(b2);
    wire [25:0] prod_next = accum + (multiplier[0] ? multiplicand : 26'd0);
    wire [27:0] product = {2'b00,prod_next};
    wire ready = (state==COLLECT);
    wire valid = (state==DONE);
    wire alarm = valid && ((p_a>=28'd16384)||(p_b>=28'd16384));
    wire dominant = valid && (p_b>p_a);
    reg [3:0] nibble;
    always @* begin
        nibble=4'd0;
        if(valid) begin
            case(read_idx)
                4'd0: nibble=p_a[3:0]; 4'd1: nibble=p_a[7:4];
                4'd2: nibble=p_a[11:8]; 4'd3: nibble=p_a[15:12];
                4'd4: nibble=p_a[19:16]; 4'd5: nibble=p_a[23:20];
                4'd6: nibble=p_a[27:24];
                4'd7: nibble=p_b[3:0]; 4'd8: nibble=p_b[7:4];
                4'd9: nibble=p_b[11:8]; 4'd10: nibble=p_b[15:12];
                4'd11: nibble=p_b[19:16]; 4'd12: nibble=p_b[23:20];
                4'd13: nibble=p_b[27:24];
                4'd14: nibble=peak[3:0]; 4'd15: nibble=peak[7:4];
                default: nibble=4'd0;
            endcase
        end
    end
    assign uo_out = {dominant,alarm,valid,ready,nibble};
    assign uio_out=8'd0;
    assign uio_oe=8'd0;
    wire _unused = &{ena,uio_in,ui_in[7:4],shift[7],1'b0};
    always @(posedge clk) begin
        if(!rst_n || ui_in[2]) begin
            state <= !rst_n ? IDLE : COLLECT;
            shift<=0; bit_count<=0; sample_count<=0;
            a1<=0; a2<=0; b1<=0; b2<=0; peak<=0;
            op<=0; mul_count<=0; read_idx<=0;
            multiplicand<=0; multiplier<=0; accum<=0; p_a<=0; p_b<=0;
        end else begin
            case(state)
                IDLE: begin end
                COLLECT: if(ui_in[1]) begin
                    shift<=byte_in;
                    if(bit_count==3'd7) begin
                        bit_count<=0;
                        a2<=a1; a1<=x+a1-a2;
                        b2<=b1; b1<=x-b1-b2;
                        if(abs_x>peak) peak<=abs_x;
                        if(sample_count==5'd23) begin state<=PREP; op<=0; end
                        else sample_count<=sample_count+1'b1;
                    end else bit_count<=bit_count+1'b1;
                end
                PREP: begin
                    accum<=0; mul_count<=0;
                    case(op)
                        3'd0: begin multiplicand<={13'd0,ma}; multiplier<=ma; end
                        3'd1: begin multiplicand<={13'd0,na}; multiplier<=na; end
                        3'd2: begin multiplicand<={13'd0,ma}; multiplier<=na; end
                        3'd3: begin multiplicand<={13'd0,mb}; multiplier<=mb; end
                        3'd4: begin multiplicand<={13'd0,nb}; multiplier<=nb; end
                        default: begin multiplicand<={13'd0,mb}; multiplier<=nb; end
                    endcase
                    state<=MUL;
                end
                MUL: begin
                    accum<=prod_next;
                    multiplicand<=multiplicand<<1;
                    multiplier<=multiplier>>1;
                    if(mul_count==4'd12) begin
                        case(op)
                            3'd0: p_a<=product;
                            3'd1: p_a<=p_a+product;
                            3'd2: p_a<=(a1[12]^a2[12]) ? p_a+product : p_a-product;
                            3'd3: p_b<=product;
                            3'd4: p_b<=p_b+product;
                            3'd5: p_b<=(b1[12]^b2[12]) ? p_b-product : p_b+product;
                            default: begin end
                        endcase
                        if(op==3'd5) begin state<=DONE; read_idx<=0; end
                        else begin op<=op+1'b1; state<=PREP; end
                    end else mul_count<=mul_count+1'b1;
                end
                DONE: if(ui_in[3]) read_idx<=read_idx+1'b1;
                default: state<=IDLE;
            endcase
        end
    end
endmodule
`default_nettype wire
