`timescale 1ns / 1ps
import nas_pkg::*;

module lif #(
    parameter int T_WIDTH     = 32,
    parameter int F_WIDTH     = 5,
    parameter int NUM_CHANNEL = 128,
    parameter int WEIGHT      = 32,
    parameter int DECAY_SHIFT = 8
)(
    input  logic                clk,
    input  logic                rst,
    
    input  logic                in_req,
    input  logic [T_WIDTH-1:0]  in_t,
    input  logic [F_WIDTH:0]    in_f,
    
    input  logic [15:0]         idx_time_in,

    output logic                out_valid,
    output logic [T_WIDTH-1:0]  out_t,
    output logic [F_WIDTH-1:0]  out_f,
    output logic                out_p,

    output logic [T_WIDTH-1:0]  last_time_out,
    output logic [15:0]         idx_time_out
);

    localparam int DATA_WIDTH = T_WIDTH + 32;
    localparam int ADDR_WIDTH = $clog2(NUM_CHANNEL);

    logic v1, v2, v3;
    logic [T_WIDTH-1:0] t1, t2, t3;
    logic [F_WIDTH-1:0] f1, f2, f3;
    logic               p1, p2, p3;

    logic [DATA_WIDTH-1:0] mem_dout_a;
    logic [DATA_WIDTH-1:0] mem_din_b;
    logic mem_we_b;

    logic [31:0] calc_pot_result;
    logic        calc_fire;
    
    logic [15:0] prev_idx_time;
    logic [T_WIDTH-1:0] current_window_last_ts;
    logic               event_seen_in_window;

    // ----------------------------------------------------------------------
    // Main Pipeline
    // ----------------------------------------------------------------------

    always_ff @(posedge clk) begin
        if (rst) begin
            v1 <= 0; v2 <= 0; v3 <= 0;
            t1 <= '0; t2 <= '0; t3 <= '0;
            f1 <= '0; f2 <= '0; f3 <= '0;
            p1 <= '0; p2 <= '0; p3 <= '0;
            out_valid <= 0;
        end else begin
            v1 <= in_req;
            t1 <= in_t;
            f1 <= in_f[F_WIDTH:1];
            p1 <= in_f[0];

            v2 <= v1;
            t2 <= t1;
            f2 <= f1;
            p2 <= p1;

            v3 <= v2;
            t3 <= t2;
            f3 <= f2;
            p3 <= p2;
            
            out_valid <= v3;
            out_t     <= t3;
            out_f     <= f3;
            out_p     <= p3;
        end
    end

    // ----------------------------------------------------------------------
    // Last Time Tracking per Window
    // ----------------------------------------------------------------------
    always_ff @(posedge clk) begin
        if (rst) begin
            prev_idx_time        <= '0;
            current_window_last_ts <= '0;
            event_seen_in_window <= 1'b0;
            last_time_out        <= '0;
            idx_time_out         <= '0;
        end else begin

            if (out_valid) begin
                current_window_last_ts <= out_t;
                event_seen_in_window   <= 1'b1;
            end

            if (idx_time_in != prev_idx_time) begin
                idx_time_out <= idx_time_in; 
                
                if (event_seen_in_window) begin
                    last_time_out <= current_window_last_ts;
                end else begin
                    last_time_out <= '0; 
                end

                prev_idx_time        <= idx_time_in;
                event_seen_in_window <= 1'b0;
                current_window_last_ts <= '0;
            end
        end
    end

endmodule