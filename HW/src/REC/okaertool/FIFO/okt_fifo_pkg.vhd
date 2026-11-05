library ieee;
use ieee.STD_LOGIC_1164.all;
use work.okt_global_pkg.all;

package okt_fifo_pkg is
    constant TIMESTAMP_OVF         : std_logic_vector(TIMESTAMP_BITS_WIDTH - 1 downto 0) := (others => '1');
    constant FIFO_DEPTH            : integer                                             := 64 * 1024; -- * (BUFFER_BITS_WIDTH) => 4 bytes words 
    constant FIFO_ALM_FULL_OFFSET  : integer                                             := 32 * 1024;
    constant FIFO_ALM_EMPTY_OFFSET : integer                                             := 16 * 1024;
    constant USB_BURST_WORDS       : integer                                             := FIFO_ALM_EMPTY_OFFSET;
    -- USB block-throttled pipe (ECU -> PC). Must match USB_BLOCK_SIZE set in SW (bytes = 4 * USB_BLOCK_WORDS).
    constant USB_BLOCK_WORDS       : integer                                             := 256; -- 1024 B
    -- Cycles to keep ep_ready low after the last pipe read, so fill_count (2-3 cycles latency) catches up
    constant USB_READY_HOLDOFF     : integer                                             := 8;
    -- Special events written by ECU when monitoring stops (address > 256 is discarded by pyOKAERTool)
    constant ECU_END_ADDR          : std_logic_vector(31 downto 0)                       := x"3FFFFFFE"; -- ts = time since last event
    constant ECU_PAD_ADDR          : std_logic_vector(31 downto 0)                       := x"3FFFFFFF"; -- ts = 0, fills last block
end okt_fifo_pkg;

package body okt_fifo_pkg is
end okt_fifo_pkg;
