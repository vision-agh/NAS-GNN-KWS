
library ieee;
use ieee.STD_LOGIC_1164.all;
use ieee.std_logic_unsigned.all;        -- @suppress "Deprecated package"
use ieee.numeric_std.all;
use work.okt_fifo_pkg.all;
use work.okt_global_pkg.all;
use work.okt_top_pkg.all;

entity okt_ecu is                       -- Event Capture Unit
	Port(
		clk           : in  std_logic;
		rst_n         : in  std_logic;
		ecu_req_n     : in  std_logic;
		aer_data      : in  std_logic_vector(BUFFER_BITS_WIDTH - 1 downto 0);
		ecu_out_ack_n : out std_logic;
		-- CU interface
		out_data      : out std_logic_vector(BUFFER_BITS_WIDTH - 1 downto 0);
		out_rd        : in  std_logic;
		out_ready     : out std_logic;
		status    : out std_logic_vector(LEDS_BITS_WIDTH - 1 downto 0);
		cmd           : in  std_logic_vector(COMMAND_BIT_WIDTH - 1 downto 0)
	);
end okt_ecu;

architecture Behavioral of okt_ecu is

	-- stopped: not monitoring (timestamp held at 0). When monitor is disabled, ECU writes an END event
	-- (ts = time since last event) and pads the FIFO with PAD events up to a full USB block, so the PC
	-- can read every captured spike and knows the exact recording length.
	type state is (stopped, idle, req_fall_0, req_fall_1, wait_req_rise, timestamp_overflow_0, timestamp_overflow_1,
	               end_ts, end_addr, pad_ts, pad_addr);
	signal r_okt_ecu_control_state, n_okt_ecu_control_state : state;

	signal r_timestamp, n_timestamp : std_logic_vector(TIMESTAMP_BITS_WIDTH - 1 downto 0);
	--signal ecu_req_n                : std_logic;
	signal n_ack_n                  : std_logic;
	
	-- Pipelined timestamp signals (2-stage pipeline to break critical path)
	-- Stage 1: Registered timestamp and pre-decoded flags
	-- signal r_timestamp_reg     : std_logic_vector(TIMESTAMP_BITS_WIDTH - 1 downto 0);
	signal r_timestamp_is_ovf  : std_logic; -- Pre-calculated: r_timestamp = TIMESTAMP_OVF
	
	-- Stage 2: Registered arithmetic operations
	signal r_timestamp_plus_1  : std_logic_vector(TIMESTAMP_BITS_WIDTH - 1 downto 0);

	signal ECU_fifo_w_data     : std_logic_vector(BUFFER_BITS_WIDTH - 1 downto 0);
	signal ECU_fifo_w_en       : std_logic;
	signal ECU_fifo_r_data     : std_logic_vector(BUFFER_BITS_WIDTH - 1 downto 0);
	signal ECU_fifo_r_en       : std_logic;
	signal ECU_fifo_empty  		  : std_logic;
	signal ECU_fifo_full       : std_logic;
	-- signal ECU_fifo_almost_full   : std_logic;
	-- signal ECU_fifo_almost_empty   : std_logic;
	signal ECU_fifo_fill_count : integer range FIFO_DEPTH - 1 downto 0;
	--signal usb_burst : integer;

	signal ECU_usb_ready         : std_logic;
	signal ECU_fifo_r_en_end     : std_logic;
	signal ECU_fifo_r_en_latched : std_logic;
	signal ECU_usb_rd_holdoff    : integer range 0 to USB_READY_HOLDOFF;
	-- Number of words written to FIFO modulo USB block (PC always reads whole blocks)
	signal r_blk_wr_cnt          : integer range 0 to USB_BLOCK_WORDS - 1;

	signal n_command : std_logic_vector(COMMAND_BIT_WIDTH - 1 downto 0);

	-- DEBUG
	attribute MARK_DEBUG : string; 
	attribute MARK_DEBUG of rst_n, ecu_req_n, aer_data, ecu_out_ack_n, out_data, out_rd, out_ready, cmd, 
							r_okt_ecu_control_state, n_okt_ecu_control_state, r_timestamp, n_timestamp, 
							n_ack_n, ECU_fifo_w_data, ECU_fifo_w_en, ECU_fifo_r_data, ECU_fifo_r_en, 
							ECU_fifo_full, ECU_fifo_fill_count, ECU_usb_ready, ECU_fifo_r_en_end, 
							ECU_fifo_r_en_latched, n_command : signal is "TRUE";

begin

	--ecu_req_n <= req_n;
	ecu_out_ack_n <= n_ack_n;
	status <= "00000" & ECU_usb_ready & ECU_fifo_empty & ECU_fifo_full;
	n_command     <= cmd;

	ring_buffer : entity work.ring_buffer
		generic map(
			RAM_DEPTH => FIFO_DEPTH,
			RAM_WIDTH => BUFFER_BITS_WIDTH
		)
		port map(
			clk        => clk,
			rst        => rst_n,
			wr_data    => ECU_fifo_w_data,
			wr_en      => ECU_fifo_w_en,
			rd_data    => ECU_fifo_r_data,
			rd_en      => ECU_fifo_r_en,
			empty  => ECU_fifo_empty,
			full       => ECU_fifo_full,
			-- full_next => ECU_fifo_almost_full,
			fill_count => ECU_fifo_fill_count
			-- empty_next => ECU_fifo_almost_empty
		);

	out_data      <= ECU_fifo_r_data;
	ECU_fifo_r_en <= out_rd;
	out_ready     <= ECU_usb_ready;
	
	--------------------------------------------------------------------------------------------------------------------
	-- Pipelined timestamp operations (2-stage pipeline to break critical path)
	--------------------------------------------------------------------------------------------------------------------
	timestamp_pipeline : process(clk, rst_n)
	begin
		if rst_n = '0' then
			r_okt_ecu_control_state <= stopped;
			r_timestamp             <= (others => '0');
			-- Stage 1: Timestamp registration
			-- r_timestamp_reg    <= (others => '0');
			r_timestamp_is_ovf <= '0';
			-- Stage 2: Arithmetic operations
			r_timestamp_plus_1 <= (others => '0');
		elsif rising_edge(clk) then
			r_okt_ecu_control_state <= n_okt_ecu_control_state;
			r_timestamp             <= n_timestamp;
			-- === PIPELINE STAGE 1: Register timestamp and pre-decode overflow flag ===
--			r_timestamp_reg <= n_timestamp;
			
			-- Pre-calculate overflow check (combinational → register)
			if r_timestamp = TIMESTAMP_OVF then
				r_timestamp_is_ovf <= '1';
			else
				r_timestamp_is_ovf <= '0';
			end if;
			
			-- === PIPELINE STAGE 2: Arithmetic operation on registered data ===
			r_timestamp_plus_1 <= n_timestamp + 1;
		end if;
	end process timestamp_pipeline;

	-- input monitor: Stores data in fifo
	-- MODIFIED: Using pipelined signals to eliminate critical path
	input_monitor : process(r_okt_ecu_control_state, ecu_req_n, r_timestamp, aer_data, ECU_fifo_full, n_command, r_timestamp_is_ovf, r_timestamp_plus_1, r_blk_wr_cnt)
	begin
		n_okt_ecu_control_state <= r_okt_ecu_control_state;
		-- ORIGINAL (combinational path): n_timestamp <= r_timestamp + 1;
		-- NEW (registered arithmetic): Use pre-calculated r_timestamp_plus_1
		n_timestamp             <= r_timestamp_plus_1;
--		n_timestamp <= r_timestamp + 1;
		n_ack_n                 <= '1';
		ECU_fifo_w_data         <= (others => '0');
		ECU_fifo_w_en           <= '0';

		case r_okt_ecu_control_state is
			when stopped =>
				n_timestamp <= (others => '0');
				if (n_command(0) = '1') then
					n_okt_ecu_control_state <= idle;
				end if;

			when idle =>
				if (n_command(0) = '0') then
					n_okt_ecu_control_state <= end_ts;

				elsif (ecu_req_n = '0' and n_command(0) = '1') then
					n_okt_ecu_control_state <= req_fall_0;

				-- ORIGINAL (combinational comparison): elsif (r_timestamp = TIMESTAMP_OVF and n_command(0) = '1') then
				-- NEW (registered flag): Use pre-calculated r_timestamp_is_ovf
				elsif (r_timestamp_is_ovf = '1' and n_command(0) = '1') then
--				elsif (r_timestamp = TIMESTAMP_OVF and n_command(0) = '1') then
					n_okt_ecu_control_state <= timestamp_overflow_0;
				end if;

			when req_fall_0 =>
				-- ORIGINAL (combinational comparison): if (r_timestamp = TIMESTAMP_OVF) then
				-- NEW (registered flag): Use pre-calculated r_timestamp_is_ovf
				if (r_timestamp_is_ovf = '1') then
--				if (r_timestamp = TIMESTAMP_OVF) then
					n_okt_ecu_control_state <= timestamp_overflow_0;

				elsif (ECU_fifo_full = '0') then
--					ECU_fifo_w_data(TIMESTAMP_BITS_WIDTH - 1 downto 0) <= r_timestamp_reg;
					ECU_fifo_w_data(TIMESTAMP_BITS_WIDTH - 1 downto 0) <= r_timestamp;
					ECU_fifo_w_en                                      <= '1';
					n_timestamp                                        <= (others => '0');
					n_okt_ecu_control_state                            <= req_fall_1;
				end if;

			when req_fall_1 =>
				if (ECU_fifo_full = '0') then
					ECU_fifo_w_data(BUFFER_BITS_WIDTH - 1 downto 0) <= aer_data;
					ECU_fifo_w_en                                   <= '1';
					--n_timestamp                                 <= (others => '0');
					--n_ack_n                                     <= '0';
					n_okt_ecu_control_state                         <= wait_req_rise;
				end if;

			when wait_req_rise =>
				n_ack_n <= '0';
				if (ecu_req_n = '1') then
					n_okt_ecu_control_state <= idle;
				end if;

			when timestamp_overflow_0 =>
				if (ECU_fifo_full = '0') then
					ECU_fifo_w_data         <= (others => '1');
					ECU_fifo_w_en           <= '1';
					n_timestamp             <= (others => '0');
					n_okt_ecu_control_state <= timestamp_overflow_1;
				end if;

			when timestamp_overflow_1 =>
				if (ECU_fifo_full = '0') then
					ECU_fifo_w_data         <= (others => '0');
					ECU_fifo_w_en           <= '1';
					n_timestamp             <= (others => '0');
					n_okt_ecu_control_state <= idle;
				end if;

			when end_ts =>
				if (ECU_fifo_full = '0') then
					ECU_fifo_w_data         <= r_timestamp;
					ECU_fifo_w_en           <= '1';
					n_timestamp             <= (others => '0');
					n_okt_ecu_control_state <= end_addr;
				end if;

			when end_addr =>
				n_timestamp <= (others => '0');
				if (ECU_fifo_full = '0') then
					ECU_fifo_w_data         <= ECU_END_ADDR;
					ECU_fifo_w_en           <= '1';
					n_okt_ecu_control_state <= pad_ts;
				end if;

			when pad_ts =>
				n_timestamp <= (others => '0');
				if (r_blk_wr_cnt = 0) then
					n_okt_ecu_control_state <= stopped;
				elsif (ECU_fifo_full = '0') then
					ECU_fifo_w_data         <= (others => '0');
					ECU_fifo_w_en           <= '1';
					n_okt_ecu_control_state <= pad_addr;
				end if;

			when pad_addr =>
				n_timestamp <= (others => '0');
				if (ECU_fifo_full = '0') then
					ECU_fifo_w_data         <= ECU_PAD_ADDR;
					ECU_fifo_w_en           <= '1';
					n_okt_ecu_control_state <= pad_ts;
				end if;
		end case;
	end process;

	block_write_counter : process(clk, rst_n)
	begin
		if rst_n = '0' then
			r_blk_wr_cnt <= 0;
		elsif rising_edge(clk) then
			if ECU_fifo_w_en = '1' and ECU_fifo_full = '0' then
				if r_blk_wr_cnt = USB_BLOCK_WORDS - 1 then
					r_blk_wr_cnt <= 0;
				else
					r_blk_wr_cnt <= r_blk_wr_cnt + 1;
				end if;
			end if;
		end if;
	end process block_write_counter;


--signals_update : process(clk, rst_n)
--	begin
--		if rst_n = '0' then
--			r_okt_ecu_control_state <= idle;
--			r_timestamp             <= (others => '0');
--		
--		elsif rising_edge(clk) then
--			r_okt_ecu_control_state <= n_okt_ecu_control_state;
--			r_timestamp             <= n_timestamp;
--		end if;
--
--	end process signals_update;
--
--	-- input monitor: Stores data in fifo
--	input_monitor: process(r_okt_ecu_control_state, ecu_req_n, r_timestamp, aer_data, ECU_fifo_full, n_command)
--	begin
--		n_okt_ecu_control_state <= r_okt_ecu_control_state;
--		n_timestamp             <= r_timestamp + 1;
--		n_ack_n                 <= '1';
--		ECU_fifo_w_data             <= (others => '0');
--		ECU_fifo_w_en               <= '0';
--
--		case r_okt_ecu_control_state is
--			when idle =>
--				if (ecu_req_n = '0' and n_command(0) = '1' ) then
--					n_okt_ecu_control_state <= req_fall_0;
--
--				elsif (r_timestamp = TIMESTAMP_OVF and n_command(0) = '1' ) then
--					n_okt_ecu_control_state <= timestamp_overflow_0;
--				end if;
--
--			when req_fall_0 =>
--				if (r_timestamp = TIMESTAMP_OVF) then
--					n_okt_ecu_control_state <= timestamp_overflow_0;
--
--				elsif (ECU_fifo_full= '0') then
--					ECU_fifo_w_data(TIMESTAMP_BITS_WIDTH - 1 downto 0) <= r_timestamp;
--					ECU_fifo_w_en                                      <= '1';
--					n_timestamp                                    <= (others => '0');
--					n_okt_ecu_control_state                        <= req_fall_1;
--				end if;
--
--			when req_fall_1 =>
--				if (ECU_fifo_full= '0') then
--					ECU_fifo_w_data(BUFFER_BITS_WIDTH - 1 downto 0) <= aer_data;
--					ECU_fifo_w_en                                   <= '1';
--					--n_timestamp                                 <= (others => '0');
--					--n_ack_n                                     <= '0';
--					n_okt_ecu_control_state                     <= wait_req_rise;
--				end if;
--
--			when wait_req_rise =>
--				n_ack_n <= '0';
--				if (ecu_req_n = '1') then
--					n_okt_ecu_control_state <= idle;
--				end if;
--
--			when timestamp_overflow_0 =>
--				if (ECU_fifo_full= '0') then
--					ECU_fifo_w_data             <= (others => '1');
--					ECU_fifo_w_en               <= '1';
--					n_timestamp             <= (others => '0');
--					n_okt_ecu_control_state <= timestamp_overflow_1;
--				end if;
--
--			when timestamp_overflow_1 =>
--				if (ECU_fifo_full= '0') then
--					ECU_fifo_w_data             <= (others => '0');
--					ECU_fifo_w_en               <= '1';
--					n_timestamp             <= (others => '0');
--					n_okt_ecu_control_state <= idle;
--				end if;
--		end case;
--	end process;


	control_ECU_usb_ready : process(clk, rst_n) is
		-- variable usb_burst : integer range 0 to USB_BURST_WORDS;
	begin
		if rst_n = '0' then
			ECU_usb_ready         <= '0';
			ECU_usb_rd_holdoff    <= 0;
			-- usb_burst             := 0;
			ECU_fifo_r_en_end     <= '0';
			ECU_fifo_r_en_latched <= '0';

		elsif rising_edge(clk) then
			ECU_fifo_r_en_latched <= ECU_fifo_r_en;

			if ECU_fifo_r_en_latched = '1' and ECU_fifo_r_en = '0' then
				ECU_fifo_r_en_end <= '1';
			else
				ECU_fifo_r_en_end <= '0';
			end if;

			-- if ECU_fifo_fill_count > FIFO_ALM_EMPTY_OFFSET then
			-- 	ECU_usb_ready <= '1';
			-- 	usb_burst     := USB_BURST_WORDS;
			-- elsif ECU_usb_ready = '1' then
			-- 	usb_burst := usb_burst - 1;
			-- 	if usb_burst = 0 or ECU_fifo_r_en_end = '1' then
			-- 		ECU_usb_ready <= '0';
			-- 	end if;
			-- end if;
			-- fill_count lags the real FIFO state by a few cycles, so after a block read keep ready low
			-- until it settles; otherwise the next block could start on a stale count and underflow the FIFO.
			if ECU_fifo_r_en = '1' then
				ECU_usb_rd_holdoff <= USB_READY_HOLDOFF;
			elsif ECU_usb_rd_holdoff /= 0 then
				ECU_usb_rd_holdoff <= ECU_usb_rd_holdoff - 1;
			end if;

			if ECU_fifo_r_en = '0' and ECU_usb_rd_holdoff = 0 and ECU_fifo_fill_count >= USB_BLOCK_WORDS then
				ECU_usb_ready <= '1';
			else
				ECU_usb_ready <= '0';
			end if;
		end if;
	end process;

end Behavioral;

