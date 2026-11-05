--///////////////////////////////////////////////////////////////////////////////
--//                                                                           //
--//    Copyright © 2016  Angel Francisco Jimenez-Fernandez                    //
--//                                                                           //
--//    This file is part of OpenNAS.                                          //
--//                                                                           //
--//    OpenNAS is free software: you can redistribute it and/or modify        //
--//    it under the terms of the GNU General Public License as published by   //
--//    the Free Software Foundation, either version 3 of the License, or      //
--//    (at your option) any later version.                                    //
--//                                                                           //
--//    OpenNAS is distributed in the hope that it will be useful,             //
--//    but WITHOUT ANY WARRANTY; without even the implied warranty of         //
--//    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.See the            //
--//    GNU General Public License for more details.                           //
--//                                                                           //
--//    You should have received a copy of the GNU General Public License      //
--//    along with OpenNAS. If not, see <http://www.gnu.org/licenses/>.        //
--//                                                                           //
--///////////////////////////////////////////////////////////////////////////////


library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.STD_LOGIC_ARITH.ALL;
use IEEE.STD_LOGIC_UNSIGNED.ALL;

entity PFBank_32CH is
    Port (
        clock      : in  STD_LOGIC;
        rst        : in  STD_LOGIC;
        spikes_in  : in  STD_LOGIC_VECTOR(1 downto 0);
        spikes_out : out STD_LOGIC_VECTOR(63 downto 0)
    );
end PFBank_32CH;

architecture PFBank_arq of PFBank_32CH is

    component spikes_BPF_HQ is
        Generic (
            GL             : INTEGER := 11;
            SAT            : INTEGER := 1023
        );
        Port (
            CLK            : in  STD_LOGIC;
            RST            : in  STD_LOGIC;
            FREQ_DIV       : in  STD_LOGIC_VECTOR(7 downto 0);
            SPIKES_DIV     : in  STD_LOGIC_VECTOR(15 downto 0);
            SPIKES_DIV_FB  : in  STD_LOGIC_VECTOR(15 downto 0);
            SPIKES_DIV_OUT : in  STD_LOGIC_VECTOR(15 downto 0);
            spike_in_p     : in  STD_LOGIC;
            spike_in_n     : in  STD_LOGIC;
            spike_out_p    : out STD_LOGIC;
            spike_out_n    : out STD_LOGIC
        );
    end component;

    signal not_rst: std_logic;

    begin

        not_rst <= not rst;

        --Ideal cutoff: 2100.0000Hz - Real cutoff: 2099.9037Hz - Error: 0.0046%
        U_BPF_0: spikes_BPF_HQ
        Generic Map (
            GL             => 11,
            SAT            => 1023
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"6C16",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(1),
            spike_out_n    => spikes_out(0) 
        );

        --Ideal cutoff: 1807.2559Hz - Real cutoff: 1807.1542Hz - Error: 0.0056%
        U_BPF_1: spikes_BPF_HQ
        Generic Map (
            GL             => 12,
            SAT            => 2047
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"7C06",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(3),
            spike_out_n    => spikes_out(2) 
        );

        --Ideal cutoff: 1555.3208Hz - Real cutoff: 1555.2341Hz - Error: 0.0056%
        U_BPF_2: spikes_BPF_HQ
        Generic Map (
            GL             => 12,
            SAT            => 2047
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"6ABC",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(5),
            spike_out_n    => spikes_out(4) 
        );

        --Ideal cutoff: 1338.5060Hz - Real cutoff: 1338.4325Hz - Error: 0.0055%
        U_BPF_3: spikes_BPF_HQ
        Generic Map (
            GL             => 12,
            SAT            => 2047
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"5BDB",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(7),
            spike_out_n    => spikes_out(6) 
        );

        --Ideal cutoff: 1151.9156Hz - Real cutoff: 1151.8735Hz - Error: 0.0037%
        U_BPF_4: spikes_BPF_HQ
        Generic Map (
            GL             => 12,
            SAT            => 2047
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"7694",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(9),
            spike_out_n    => spikes_out(8) 
        );

        --Ideal cutoff: 991.3363Hz - Real cutoff: 991.2881Hz - Error: 0.0049%
        U_BPF_5: spikes_BPF_HQ
        Generic Map (
            GL             => 12,
            SAT            => 2047
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"660C",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(11),
            spike_out_n    => spikes_out(10) 
        );

        --Ideal cutoff: 853.1421Hz - Real cutoff: 853.0906Hz - Error: 0.0060%
        U_BPF_6: spikes_BPF_HQ
        Generic Map (
            GL             => 13,
            SAT            => 4095
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"7518",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(13),
            spike_out_n    => spikes_out(12) 
        );

        --Ideal cutoff: 734.2124Hz - Real cutoff: 734.1600Hz - Error: 0.0071%
        U_BPF_7: spikes_BPF_HQ
        Generic Map (
            GL             => 13,
            SAT            => 4095
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"64C5",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(15),
            spike_out_n    => spikes_out(14) 
        );

        --Ideal cutoff: 631.8617Hz - Real cutoff: 631.8210Hz - Error: 0.0065%
        U_BPF_8: spikes_BPF_HQ
        Generic Map (
            GL             => 13,
            SAT            => 4095
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"56B9",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(17),
            spike_out_n    => spikes_out(16) 
        );

        --Ideal cutoff: 543.7790Hz - Real cutoff: 543.7589Hz - Error: 0.0037%
        U_BPF_9: spikes_BPF_HQ
        Generic Map (
            GL             => 13,
            SAT            => 4095
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"6FF4",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(19),
            spike_out_n    => spikes_out(18) 
        );

        --Ideal cutoff: 467.9751Hz - Real cutoff: 467.9438Hz - Error: 0.0067%
        U_BPF_10: spikes_BPF_HQ
        Generic Map (
            GL             => 13,
            SAT            => 4095
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"6058",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(21),
            spike_out_n    => spikes_out(20) 
        );

        --Ideal cutoff: 402.7384Hz - Real cutoff: 402.7108Hz - Error: 0.0069%
        U_BPF_11: spikes_BPF_HQ
        Generic Map (
            GL             => 14,
            SAT            => 8191
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"6E8D",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(23),
            spike_out_n    => spikes_out(22) 
        );

        --Ideal cutoff: 346.5959Hz - Real cutoff: 346.5752Hz - Error: 0.0060%
        U_BPF_12: spikes_BPF_HQ
        Generic Map (
            GL             => 14,
            SAT            => 8191
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"5F24",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(25),
            spike_out_n    => spikes_out(24) 
        );

        --Ideal cutoff: 298.2798Hz - Real cutoff: 298.2611Hz - Error: 0.0063%
        U_BPF_13: spikes_BPF_HQ
        Generic Map (
            GL             => 14,
            SAT            => 8191
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"7AD1",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(27),
            spike_out_n    => spikes_out(26) 
        );

        --Ideal cutoff: 256.6990Hz - Real cutoff: 256.6823Hz - Error: 0.0065%
        U_BPF_14: spikes_BPF_HQ
        Generic Map (
            GL             => 14,
            SAT            => 8191
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"69B2",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(29),
            spike_out_n    => spikes_out(28) 
        );

        --Ideal cutoff: 220.9146Hz - Real cutoff: 220.9068Hz - Error: 0.0035%
        U_BPF_15: spikes_BPF_HQ
        Generic Map (
            GL             => 15,
            SAT            => 16383
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"7949",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(31),
            spike_out_n    => spikes_out(30) 
        );

        --Ideal cutoff: 190.1187Hz - Real cutoff: 190.1069Hz - Error: 0.0062%
        U_BPF_16: spikes_BPF_HQ
        Generic Map (
            GL             => 15,
            SAT            => 16383
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"6860",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(33),
            spike_out_n    => spikes_out(32) 
        );

        --Ideal cutoff: 163.6158Hz - Real cutoff: 163.6044Hz - Error: 0.0070%
        U_BPF_17: spikes_BPF_HQ
        Generic Map (
            GL             => 15,
            SAT            => 16383
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"59D3",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(35),
            spike_out_n    => spikes_out(34) 
        );

        --Ideal cutoff: 140.8074Hz - Real cutoff: 140.8015Hz - Error: 0.0042%
        U_BPF_18: spikes_BPF_HQ
        Generic Map (
            GL             => 15,
            SAT            => 16383
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"73F5",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(37),
            spike_out_n    => spikes_out(36) 
        );

        --Ideal cutoff: 121.1786Hz - Real cutoff: 121.1695Hz - Error: 0.0075%
        U_BPF_19: spikes_BPF_HQ
        Generic Map (
            GL             => 15,
            SAT            => 16383
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"63CA",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(39),
            spike_out_n    => spikes_out(38) 
        );

        --Ideal cutoff: 104.2860Hz - Real cutoff: 104.2813Hz - Error: 0.0045%
        U_BPF_20: spikes_BPF_HQ
        Generic Map (
            GL             => 16,
            SAT            => 32767
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"7282",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(41),
            spike_out_n    => spikes_out(40) 
        );

        --Ideal cutoff: 89.7484Hz - Real cutoff: 89.7423Hz - Error: 0.0068%
        U_BPF_21: spikes_BPF_HQ
        Generic Map (
            GL             => 16,
            SAT            => 32767
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"628B",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(43),
            spike_out_n    => spikes_out(42) 
        );

        --Ideal cutoff: 77.2373Hz - Real cutoff: 77.2333Hz - Error: 0.0051%
        U_BPF_22: spikes_BPF_HQ
        Generic Map (
            GL             => 16,
            SAT            => 32767
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"7F36",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(45),
            spike_out_n    => spikes_out(44) 
        );

        --Ideal cutoff: 66.4702Hz - Real cutoff: 66.4663Hz - Error: 0.0060%
        U_BPF_23: spikes_BPF_HQ
        Generic Map (
            GL             => 16,
            SAT            => 32767
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"6D7A",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(47),
            spike_out_n    => spikes_out(46) 
        );

        --Ideal cutoff: 57.2042Hz - Real cutoff: 57.2011Hz - Error: 0.0054%
        U_BPF_24: spikes_BPF_HQ
        Generic Map (
            GL             => 17,
            SAT            => 65535
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"7D9F",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(49),
            spike_out_n    => spikes_out(48) 
        );

        --Ideal cutoff: 49.2298Hz - Real cutoff: 49.2272Hz - Error: 0.0053%
        U_BPF_25: spikes_BPF_HQ
        Generic Map (
            GL             => 17,
            SAT            => 65535
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"6C1C",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(51),
            spike_out_n    => spikes_out(50) 
        );

        --Ideal cutoff: 42.3671Hz - Real cutoff: 42.3650Hz - Error: 0.0049%
        U_BPF_26: spikes_BPF_HQ
        Generic Map (
            GL             => 17,
            SAT            => 65535
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"5D0A",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(53),
            spike_out_n    => spikes_out(52) 
        );

        --Ideal cutoff: 36.4610Hz - Real cutoff: 36.4597Hz - Error: 0.0036%
        U_BPF_27: spikes_BPF_HQ
        Generic Map (
            GL             => 17,
            SAT            => 65535
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"781B",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(55),
            spike_out_n    => spikes_out(54) 
        );

        --Ideal cutoff: 31.3783Hz - Real cutoff: 31.3762Hz - Error: 0.0066%
        U_BPF_28: spikes_BPF_HQ
        Generic Map (
            GL             => 17,
            SAT            => 65535
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"02",
            SPIKES_DIV     => x"675C",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(57),
            spike_out_n    => spikes_out(56) 
        );

        --Ideal cutoff: 27.0041Hz - Real cutoff: 27.0024Hz - Error: 0.0063%
        U_BPF_29: spikes_BPF_HQ
        Generic Map (
            GL             => 18,
            SAT            => 131071
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"769A",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(59),
            spike_out_n    => spikes_out(58) 
        );

        --Ideal cutoff: 23.2397Hz - Real cutoff: 23.2387Hz - Error: 0.0043%
        U_BPF_30: spikes_BPF_HQ
        Generic Map (
            GL             => 18,
            SAT            => 131071
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"6612",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(61),
            spike_out_n    => spikes_out(60) 
        );

        --Ideal cutoff: 20.0000Hz - Real cutoff: 19.9988Hz - Error: 0.0062%
        U_BPF_31: spikes_BPF_HQ
        Generic Map (
            GL             => 18,
            SAT            => 131071
        )
        Port Map (
            CLK            => clock,
            RST            => not_rst,
            FREQ_DIV       => x"01",
            SPIKES_DIV     => x"57D7",
            SPIKES_DIV_FB  => x"7FFF",
            SPIKES_DIV_OUT => x"0206",
            spike_in_p     => spikes_in(1),
            spike_in_n     => spikes_in(0),
            spike_out_p    => spikes_out(63),
            spike_out_n    => spikes_out(62) 
        );

end PFBank_arq;
