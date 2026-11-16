"""Nagrywanie z OKAERTool dla bitstreamu `rec` z ECU wysylajacym END/PAD.

Po zatrzymaniu monitora FPGA dopisuje zdarzenie END (ts = czas od ostatniego spike'a)
i dopelnia ostatni blok USB zdarzeniami PAD (ts = 0), wiec PC dostaje WSZYSTKIE spike'i
i zna dokladna dlugosc nagrania. Zamiast Okaertool.monitor() uzywaj monitor() z tego modulu.
"""
import time

import numpy as np
import pyOKAERTool as okt
from pyOKAERTool import ok

# Rozmiar bloku USB w bajtach. MUSI byc rowny 4 * USB_BLOCK_WORDS z HW/src/REC/okaertool/FIFO/okt_fifo_pkg.vhd
# (FPGA wystawia ep_ready, gdy ma w FIFO pelny blok; inny blok w SW = rozjechany strumien).
BLOCKSIZE = 1024
END_ADDR = 0x3FFFFFFE
PAD_ADDR = 0x3FFFFFFF
OKT_FREQ = 100.8e6  # [Hz] zegar timestampow (okClk)
# Krotki timeout pojedynczego odczytu: timeout = "brak danych", nie blad.
# Dzieki temu petla czesto sprawdza zegar i konczy nagranie punktualnie.
READ_TIMEOUT_MS = 10
DRAIN_TIMEOUT = 1.0  # [s] max czas czekania na END po przejsciu w idle


def setup(opal):
    """Wolac po opal.init(): init() nadpisuje USB_BLOCK_SIZE (16 KB dla USB3) i sam ustawia timeout."""
    opal.USB_BLOCK_SIZE = BLOCKSIZE
    opal.USB_TRANSFER_LENGTH = BLOCKSIZE  # 1 blok na odczyt -> timeout nie gubi czesciowego transferu
    opal.USB_TRANSFER_TIMEOUT_MS = READ_TIMEOUT_MS
    opal.device.SetTimeout(READ_TIMEOUT_MS)


def _read_block(opal, buffer):
    """Zwraca liczbe odczytanych bajtow, 0 przy timeoucie; rzuca wyjatek przy innym bledzie."""
    n = opal.device.ReadFromBlockPipeOut(opal.OUTPIPE_ENDPOINT, opal.USB_BLOCK_SIZE, buffer)
    if n == ok.okCFrontPanel.Timeout:
        return 0
    if n < 0:
        raise RuntimeError(f"USB read error: {ok.okCFrontPanel_GetErrorString(n)}")
    return n


def _has_end(block):
    addr = np.frombuffer(block, dtype=np.uint32)[1::2]
    return bool(np.any(addr == END_ADDR))


def parse(raw, num_inputs=3):
    """Wektorowy odpowiednik Okaertool._process_buffer + obsluga END/PAD.
    Zwraca (lista Spikes po jednej na wejscie, timestamp konca nagrania albo None)."""
    spikes = [okt.main.Spikes(addresses=[], timestamps=[]) for _ in range(num_inputs)]
    data = np.frombuffer(raw, dtype=np.uint32)
    data = data[: len(data) // 2 * 2].reshape(-1, 2)
    if len(data) == 0:
        return spikes, None

    ts = data[:, 0].astype(np.int64)
    addr = data[:, 1]
    null = (ts == 0) & (addr == 0)
    bad_addr = (addr & 0x3FFFFFFF) > 256
    overflow = ts == 0xFFFFFFFF
    is_end = addr == END_ADDR

    # Zdarzenia null/PAD i ze zlym adresem nie zwiekszaja globalnego timestampu (jak w bibliotece),
    # END tak - jego ts to czas od ostatniego spike'a do zatrzymania monitora.
    valid = ~null & (~bad_addr | is_end)
    abs_ts = np.cumsum(np.where(valid, ts, 0))
    is_spike = valid & ~overflow & ~is_end
    end_ts = int(abs_ts[np.flatnonzero(is_end)[0]]) if is_end.any() else None

    input_idx = (addr >> 30).astype(np.int64)
    for i in range(num_inputs):
        sel = is_spike & (input_idx == i)
        spikes[i].timestamps = abs_ts[sel].tolist()
        spikes[i].addresses = (addr[sel] & 0x3FFFFFFF).astype(np.int64).tolist()
    return spikes, end_ts


def monitor(opal, duration, inputs):
    """Nagrywa `duration` sekund i zwraca (spikes, end_ts): wszystkie spike'i + dlugosc nagrania w tickach FPGA."""
    chunks = []
    buffer = bytearray(opal.USB_TRANSFER_LENGTH)

    opal.reset_timestamp()
    opal.__select_inputs__(inputs=inputs)
    opal.__select_command__(['monitor'])
    start = time.perf_counter()
    deadline = start + duration
    timeouts = 0
    try:
        while time.perf_counter() < deadline:
            n = _read_block(opal, buffer)
            if n:
                chunks.append(bytes(buffer[:n]))
            else:
                timeouts += 1
    finally:
        opal.__select_command__(['idle'])
    elapsed = time.perf_counter() - start

    # Czytaj reszte FIFO az do bloku z END (FPGA dopelnia go PAD-ami do pelnego bloku)
    got_end = False
    drain_end = time.perf_counter() + DRAIN_TIMEOUT
    while not got_end and time.perf_counter() < drain_end:
        n = _read_block(opal, buffer)
        if n:
            chunks.append(bytes(buffer[:n]))
            got_end = _has_end(chunks[-1])
    if not got_end:
        opal.logger.warning("Nie odebrano END - czesc spike'ow mogla zostac w FIFO (czy bitstream ma nowy ECU?)")

    spikes, end_ts = parse(b"".join(chunks), opal.NUM_INPUTS)
    opal.logger.info(f"Nagrywanie: {elapsed:.3f} s (FPGA: {end_ts / OKT_FREQ if end_ts else float('nan'):.3f} s), "
                     f"{sum(s.get_num_spikes() for s in spikes)} spike'ow, pustych odczytow: {timeouts}")
    return spikes, end_ts
