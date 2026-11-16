"""
KWS Demo - "Voice Maze"
========================
Interactive game controlled by voice through the keyword-spotting system
(FPGA + GRU-GCNN KWS). Built on the continuous-mode logic from
kws_continuous.py (same FrontPanel communication with the FPGA, same
frame-reading/classification logic), but instead of printing results to the
console it feeds them as controls into a simple "collect coins, avoid mines"
game.

Keywords and what they do in the game:
    GO                 - start / resume the game
    STOP                - pause
    UP/DOWN/LEFT/RIGHT   - move the player one cell
    YES                 - restart after a win/loss
    NO                  - quit after a win/loss
    ON / OFF, UNKNOWN    - recognized but not bound to any action

The GUI always shows the live TOP-3 ranking of currently recognized words
together with their confidence (bar + percentage).

Run:
    python demo.py       # normal mode, requires a connected FPGA
    python demo.py --sim # simulation mode (no hardware, random words) -
                          #   useful for testing the game/GUI on its own

Keyboard controls (fallback / for testing, works alongside voice):
    arrows - move, Enter - GO, Backspace - STOP, Y/N - yes/no, Esc/Q - quit
"""

import argparse
import os
import random
import struct
import sys
import time
from collections import deque

import pygame

# --------------------------------------------------------------------------
# Project paths / bitstream (as in kws_continuous.py)
# --------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
BIT_FILE = os.path.join(REPO_ROOT, "HW", "vivado", "kws", "kws_system.runs", "impl_1", "ok_top_wrapper.bit")

WORDS_COMM = [
    "yes", "no", "up", "down", "left",
    "right", "on", "off", "stop", "go", "unknown"
]

BYTES_PER_FRAME = 16
CONFIDENCE_THRESHOLD = 190
NUM_FRAMES = 100


# ==========================================================================
# FPGA communication / speech recognition layer (backend)
# ==========================================================================
class KWSBackend:
    """Reads classifications from the FPGA (or simulates them) and publishes
    the latest TOP-3 ranking plus a queue of accepted word commands.

    No background thread - poll() is called once per game frame from the
    main loop (main thread), exactly as in kws_continuous.py, where all
    access to FrontPanel/dp happens from a single thread. Sticking to this
    pattern is deliberate: FrontPanel/libokFrontPanel is not guaranteed to
    be safe to call from multiple threads."""

    def __init__(self, sim=False):
        self.sim = sim
        self.dp = None

        self.top3 = [("-", 0.0), ("-", 0.0), ("-", 0.0)]
        self.connected = sim
        self.command_queue = deque(maxlen=32)
        self._iteration = 0
        self._next_sim_time = 0.0
        self._armed = False

        if not sim:
            self._init_fpga()

    # ---- FPGA initialization (identical logic to kws_continuous.py) ----
    def _init_fpga(self):
        import ok

        devices = ok.FrontPanelDevices()
        dev = devices.Open("")
        if dev is None:
            raise RuntimeError("OpalKelly device not found (check the USB connection).")

        cfg_result = dev.ConfigureFPGA(BIT_FILE)
        if cfg_result != 0:
            raise RuntimeError(f"FPGA configuration failed (code {cfg_result}).")

        # Let the device settle after reprogramming before touching its
        # endpoints - a fixed pause here (independent of how fast pygame
        # happens to start up) avoids racing the FPGA's USB re-enumeration.
        time.sleep(0.3)

        dp = dev.GetFPGADataPortClassic()
        if dp is None:
            raise RuntimeError("Failed to get the FPGA Data Port.")

        self.dp = dp
        self.connected = True

    def _reset_pipeline(self):
        self.dp.SetWireInValue(0x00, 1, 1)
        self.dp.UpdateWireIns()
        time.sleep(0.01)
        self.dp.SetWireInValue(0x00, 0, 1)
        self.dp.UpdateWireIns()
        time.sleep(0.01)

    def _arm_pipeline(self):
        self.dp.SetWireInValue(0x01, 1, 1)
        self.dp.UpdateWireIns()
        time.sleep(0.01)

    def _disarm_pipeline(self):
        self.dp.SetWireInValue(0x01, 0, 1)
        self.dp.UpdateWireIns()
        time.sleep(0.01)

    def _read_frame_batch(self, no_frames):
        read_size = no_frames * BYTES_PER_FRAME
        buf = bytearray(read_size)
        self.dp.ReadFromPipeOut(0xA0, buf)

        captured_frames = []
        for i in range(0, read_size, BYTES_PER_FRAME):
            chunk = buf[i:i + BYTES_PER_FRAME]
            word1, word2, word3, word4 = struct.unpack('<IIII', chunk)

            if word1 == 0 and word2 == 0 and word3 == 0 and word4 == 0:
                continue

            confidence = word4 & 0xFF
            class_scores = [
                (word4 >> 8) & 0xFF,
                (word4 >> 16) & 0xFF,
                (word4 >> 24) & 0xFF,
                word3 & 0xFF,
                (word3 >> 8) & 0xFF,
                (word3 >> 16) & 0xFF,
                (word3 >> 24) & 0xFF,
                word2 & 0xFF,
                (word2 >> 8) & 0xFF,
                (word2 >> 16) & 0xFF,
                (word2 >> 24) & 0xFF,
            ]
            class_scores[10] = class_scores[10] - 50
            captured_frames.append({"confidence": confidence, "scores": class_scores})
        return captured_frames

    def _classify_batch(self, frames, confidence_threshold=CONFIDENCE_THRESHOLD):
        high_conf_frames = [f for f in frames if f["confidence"] > confidence_threshold]
        if not high_conf_frames:
            return None

        avg_scores = [0.0] * 11
        for frame in high_conf_frames:
            for class_idx in range(11):
                avg_scores[class_idx] += frame["scores"][class_idx]
        avg_scores = [s / len(high_conf_frames) for s in avg_scores]

        # Normalize to "confidence" 0-100% relative to the sum of the scores
        # (only for the sake of a readable bar display in the GUI).
        total = sum(max(s, 0.0) for s in avg_scores) or 1.0
        ranked_idx = sorted(range(11), key=lambda i: avg_scores[i], reverse=True)
        ranked = [(WORDS_COMM[i], 100.0 * max(avg_scores[i], 0.0) / total) for i in ranked_idx]
        return ranked

    def _publish(self, ranked):
        self.top3 = ranked[:3]
        top1_word = ranked[0][0]
        if top1_word != "unknown":
            self.command_queue.append(top1_word)

    def get_top3(self):
        return list(self.top3)

    def pop_command(self):
        try:
            return self.command_queue.popleft()
        except IndexError:
            return None

    def poll(self):
        """Polls the FPGA once - called every frame from the main game loop.
        The body of this function is exactly the same logic as in the
        while-loop in kws_continuous.py: UpdateWireOuts, check the FIFO
        counter (0x20) against NUM_FRAMES, and - if reached - read
        int(fifo_cnt/4) frames from PipeOut 0xA0 (that's how the original
        does it and it's meant to stay that way)."""
        if self.sim:
            self._poll_sim()
            return

        if not self._armed:
            # Only done on the first poll() (i.e. already in the game loop,
            # after pygame has had a chance to initialize) - not right away
            # in __init__, immediately after ConfigureFPGA(). A WireIn call
            # too soon after reprogramming the FPGA (before the USB endpoints
            # have stabilized) can segfault the native FrontPanel library.
            self._reset_pipeline()
            self._arm_pipeline()
            self._armed = True

        self.dp.UpdateWireOuts()
        fifo_cnt = self.dp.GetWireOutValue(0x20)
        if fifo_cnt >= NUM_FRAMES:
            frames = self._read_frame_batch(int(fifo_cnt / 4))
            ranked = self._classify_batch(frames)
            if ranked is not None:
                self._publish(ranked)

            self._iteration += 1
            if self._iteration % 10 == 0:
                self._disarm_pipeline()
                self._reset_pipeline()
                self._arm_pipeline()

    def _poll_sim(self):
        """Hardware-free mode - random (but sensible) commands, so the game
        itself can be developed/tested without a connected FPGA."""
        now = time.time()
        if now < self._next_sim_time:
            return
        self._next_sim_time = now + random.uniform(0.5, 1.4)

        movable = ["up", "down", "left", "right", "go", "stop", "yes", "no", "on", "off"]
        pick = random.choice(movable + ["unknown"] * 3)
        scores = {w: random.uniform(0, 30) for w in WORDS_COMM}
        scores[pick] += random.uniform(60, 90)
        ranked = sorted(scores.items(), key=lambda kv: kv[1], reverse=True)
        total = sum(s for _, s in ranked) or 1.0
        ranked = [(w, 100.0 * s / total) for w, s in ranked]
        self._publish(ranked)

    def close(self):
        if not self.sim and self.dp is not None:
            self._disarm_pipeline()


# ==========================================================================
# Game: Voice Maze - collect coins, avoid mines, control with your voice
# ==========================================================================
COLS, ROWS = 13, 9
CELL = 56
BOARD_W = COLS * CELL
BOARD_H = ROWS * CELL
SIDEBAR_W = 360
MARGIN = 20
WIN_W = BOARD_W + SIDEBAR_W + MARGIN * 3
WIN_H = BOARD_H + MARGIN * 2 + 90

# Colors
BG = (18, 20, 28)
PANEL = (28, 32, 44)
GRID_BG = (24, 27, 37)
GRID_LINE = (40, 45, 60)
WALL = (70, 78, 100)
PLAYER = (86, 210, 150)
COIN = (250, 200, 70)
MINE = (230, 90, 90)
TEXT = (235, 238, 245)
SUBTEXT = (150, 158, 176)
ACCENT = (110, 170, 255)
BAR_BG = (48, 53, 70)

WALLS = {
    (3, 1), (3, 2), (3, 3), (3, 5), (3, 6), (3, 7),
    (7, 1), (7, 2), (7, 4), (7, 6), (7, 7),
    (10, 2), (10, 3), (10, 5), (10, 6),
}

STATE_MENU = "menu"
STATE_PLAYING = "playing"
STATE_PAUSED = "paused"
STATE_WIN = "win"
STATE_LOSE = "lose"


class Game:
    def __init__(self):
        self.state = STATE_MENU
        self.score = 0
        self.round_start_time = None
        self.elapsed = 0.0
        self.last_command = None
        self.last_command_time = 0.0
        self.player = (1, 1)
        self.coins = set()
        self.mines = set()
        self._new_layout()

    def _free_cells(self):
        return [
            (c, r) for c in range(COLS) for r in range(ROWS)
            if (c, r) not in WALLS
        ]

    def _new_layout(self):
        free = [c for c in self._free_cells() if c != (1, 1)]
        random.shuffle(free)
        self.mines = set(free[:6])
        remaining = [c for c in free if c not in self.mines]
        self.coins = set(remaining[:10])

    def reset_round(self):
        self.player = (1, 1)
        self.score = 0
        self._new_layout()
        self.round_start_time = time.time()
        self.elapsed = 0.0

    def handle_command(self, word):
        now = time.time()
        self.last_command = word
        self.last_command_time = now

        if self.state == STATE_MENU:
            if word == "go":
                self.state = STATE_PLAYING
                self.reset_round()
            return

        if self.state == STATE_PAUSED:
            if word == "go":
                self.state = STATE_PLAYING
            return

        if self.state == STATE_PLAYING:
            if word == "stop":
                self.state = STATE_PAUSED
                return
            if word in ("up", "down", "left", "right"):
                self._move(word)
            return

        if self.state in (STATE_WIN, STATE_LOSE):
            if word == "yes":
                self.state = STATE_PLAYING
                self.reset_round()
            elif word == "no":
                pygame.event.post(pygame.event.Event(pygame.QUIT))
            return

    def _move(self, direction):
        dx, dy = {"up": (0, -1), "down": (0, 1), "left": (-1, 0), "right": (1, 0)}[direction]
        x, y = self.player
        nx, ny = x + dx, y + dy
        if not (0 <= nx < COLS and 0 <= ny < ROWS):
            return
        if (nx, ny) in WALLS:
            return
        self.player = (nx, ny)

        if self.player in self.mines:
            self.state = STATE_LOSE
            return
        if self.player in self.coins:
            self.coins.discard(self.player)
            self.score += 10
            if not self.coins:
                self.state = STATE_WIN

    def keyboard_event(self, key):
        mapping = {
            pygame.K_UP: "up", pygame.K_DOWN: "down",
            pygame.K_LEFT: "left", pygame.K_RIGHT: "right",
            pygame.K_RETURN: "go", pygame.K_BACKSPACE: "stop",
            pygame.K_y: "yes", pygame.K_n: "no",
        }
        word = mapping.get(key)
        if word:
            self.handle_command(word)

    def update(self):
        if self.state == STATE_PLAYING and self.round_start_time:
            self.elapsed = time.time() - self.round_start_time


# ==========================================================================
# GUI drawing
# ==========================================================================
def draw_board(surface, font, font_small, game, board_origin):
    ox, oy = board_origin
    board_rect = pygame.Rect(ox, oy, BOARD_W, BOARD_H)
    pygame.draw.rect(surface, GRID_BG, board_rect, border_radius=10)

    for c in range(COLS + 1):
        x = ox + c * CELL
        pygame.draw.line(surface, GRID_LINE, (x, oy), (x, oy + BOARD_H))
    for r in range(ROWS + 1):
        y = oy + r * CELL
        pygame.draw.line(surface, GRID_LINE, (ox, y), (ox + BOARD_W, y))

    for (c, r) in WALLS:
        rect = pygame.Rect(ox + c * CELL + 2, oy + r * CELL + 2, CELL - 4, CELL - 4)
        pygame.draw.rect(surface, WALL, rect, border_radius=6)

    for (c, r) in game.mines:
        cx, cy = ox + c * CELL + CELL // 2, oy + r * CELL + CELL // 2
        pygame.draw.circle(surface, MINE, (cx, cy), CELL // 4)
        pygame.draw.circle(surface, (60, 20, 20), (cx, cy), CELL // 4, 2)

    for (c, r) in game.coins:
        cx, cy = ox + c * CELL + CELL // 2, oy + r * CELL + CELL // 2
        pygame.draw.circle(surface, COIN, (cx, cy), CELL // 5)

    px, py = game.player
    prect = pygame.Rect(ox + px * CELL + 6, oy + py * CELL + 6, CELL - 12, CELL - 12)
    pygame.draw.rect(surface, PLAYER, prect, border_radius=8)

    pygame.draw.rect(surface, GRID_LINE, board_rect, 2, border_radius=10)


def draw_bar(surface, font_small, x, y, w, h, label, value_pct, color):
    pygame.draw.rect(surface, BAR_BG, (x, y, w, h), border_radius=6)
    fill_w = max(2, int(w * min(value_pct, 100) / 100))
    pygame.draw.rect(surface, color, (x, y, fill_w, h), border_radius=6)
    txt = font_small.render(f"{label.upper():<8} {value_pct:5.1f}%", True, TEXT)
    surface.blit(txt, (x + 8, y + h // 2 - txt.get_height() // 2))


def draw_sidebar(surface, fonts, game, backend, origin, size):
    font_title, font, font_small, font_big = fonts
    x, y = origin
    w, h = size
    pygame.draw.rect(surface, PANEL, (x, y, w, h), border_radius=12)

    pad = 18
    cx = x + pad
    cy = y + pad

    title = font_title.render("Voice Maze", True, ACCENT)
    surface.blit(title, (cx, cy))
    cy += title.get_height() + 6

    status = "CONNECTED TO FPGA" if backend.connected and not backend.sim else \
        ("SIMULATION MODE" if backend.sim else "CONNECTING...")
    status_color = ACCENT if backend.sim else (110, 220, 140)
    surface.blit(font_small.render(status, True, status_color), (cx, cy))
    cy += 26

    surface.blit(font.render("Top 3 predictions:", True, SUBTEXT), (cx, cy))
    cy += 28
    bar_colors = [ACCENT, (150, 130, 220), (90, 100, 130)]
    top3 = backend.get_top3()
    for i, (word, pct) in enumerate(top3):
        draw_bar(surface, font_small, cx, cy, w - 2 * pad, 30, word, pct, bar_colors[i])
        cy += 38

    cy += 8
    last_cmd = game.last_command or "-"
    age = time.time() - game.last_command_time if game.last_command_time else 999
    fresh = age < 0.6
    cmd_color = (110, 220, 140) if fresh else SUBTEXT
    surface.blit(font.render("Last command:", True, SUBTEXT), (cx, cy))
    cy += 24
    surface.blit(font_big.render(last_cmd.upper(), True, cmd_color), (cx, cy))
    cy += 44

    surface.blit(font.render(f"Score: {game.score}", True, TEXT), (cx, cy))
    cy += 26
    surface.blit(font.render(f"Coins left: {len(game.coins)}", True, TEXT), (cx, cy))
    cy += 26
    surface.blit(font.render(f"Time: {game.elapsed:5.1f} s", True, TEXT), (cx, cy))
    cy += 34

    help_lines = [
        "GO - start / resume     STOP - pause",
        "UP DOWN LEFT RIGHT - move",
        "YES - restart (after end)  NO - quit",
        "",
        "Keyboard fallback: arrows, Enter,",
        "Backspace, Y, N, Esc",
    ]
    surface.blit(font_small.render("Keywords:", True, SUBTEXT), (cx, cy))
    cy += 22
    for line in help_lines:
        surface.blit(font_small.render(line, True, SUBTEXT), (cx, cy))
        cy += 20


def draw_overlay(surface, fonts, win_size, text, subtext, color):
    font_title, font, font_small, font_big = fonts
    w, h = win_size
    overlay = pygame.Surface((w, h), pygame.SRCALPHA)
    overlay.fill((10, 12, 18, 190))
    surface.blit(overlay, (0, 0))

    title = font_title.render(text, True, color)
    surface.blit(title, title.get_rect(center=(w // 2, h // 2 - 30)))
    if subtext:
        sub = font.render(subtext, True, TEXT)
        surface.blit(sub, sub.get_rect(center=(w // 2, h // 2 + 20)))


def main():
    parser = argparse.ArgumentParser(description="KWS Demo - Voice Maze")
    parser.add_argument("--sim", action="store_true", help="simulation mode without FPGA (for GUI testing)")
    args = parser.parse_args()

    # Open and configure the FPGA (if any) before touching pygame at all.
    # pygame.init() starts SDL's joystick/HID subsystem, which enumerates
    # every USB device on the system via libusb/hidraw - doing that while
    # the OpalKelly FrontPanel library (also libusb-based) is opening or
    # flashing the device is a known way to crash both sides with a
    # segfault. Doing the FPGA handshake first, then only initializing the
    # pygame subsystems we actually use (display + font, no joystick/audio),
    # avoids the conflict entirely.
    try:
        backend = KWSBackend(sim=args.sim)
    except RuntimeError as exc:
        print(f"FPGA initialization failed: {exc}")
        print("Run with --sim to test the game without hardware.")
        sys.exit(1)

    pygame.display.init()
    pygame.font.init()
    pygame.display.set_caption("Voice Maze")
    screen = pygame.display.set_mode((WIN_W, WIN_H))
    clock = pygame.time.Clock()

    font_title = pygame.font.SysFont("arial", 34, bold=True)
    font = pygame.font.SysFont("arial", 20)
    font_small = pygame.font.SysFont("arial", 16)
    font_big = pygame.font.SysFont("arial", 26, bold=True)
    fonts = (font_title, font, font_small, font_big)

    game = Game()

    board_origin = (MARGIN, MARGIN + 60)
    sidebar_origin = (MARGIN * 2 + BOARD_W, MARGIN)
    sidebar_size = (SIDEBAR_W, WIN_H - 2 * MARGIN)

    running = True
    while running:
        for event in pygame.event.get():
            if event.type == pygame.QUIT:
                running = False
            elif event.type == pygame.KEYDOWN:
                if event.key in (pygame.K_ESCAPE, pygame.K_q):
                    running = False
                else:
                    game.keyboard_event(event.key)

        backend.poll()

        while True:
            word = backend.pop_command()
            if word is None:
                break
            game.handle_command(word)

        game.update()

        screen.fill(BG)
        header = font_title.render("Keyword Spotting System - DEMO", True, TEXT)
        screen.blit(header, (MARGIN, 12))

        draw_board(screen, font, font_small, game, board_origin)
        draw_sidebar(screen, fonts, game, backend, sidebar_origin, sidebar_size)

        if game.state == STATE_MENU:
            draw_overlay(screen, fonts, (WIN_W, WIN_H), "Say GO to start",
                         "Collect all coins, avoid the mines", ACCENT)
        elif game.state == STATE_PAUSED:
            draw_overlay(screen, fonts, (WIN_W, WIN_H), "PAUSED",
                         "Say GO to resume", (200, 200, 90))
        elif game.state == STATE_WIN:
            draw_overlay(screen, fonts, (WIN_W, WIN_H), "YOU WIN!",
                         f"Score: {game.score}  |  YES - play again, NO - quit", (110, 220, 140))
        elif game.state == STATE_LOSE:
            draw_overlay(screen, fonts, (WIN_W, WIN_H), "YOU HIT A MINE",
                         f"Score: {game.score}  |  YES - play again, NO - quit", MINE)

        pygame.display.flip()
        clock.tick(60)

    backend.close()
    pygame.quit()


if __name__ == "__main__":
    main()
