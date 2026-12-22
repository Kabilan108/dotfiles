import contextlib
import io
import json
import os
import runpy
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

SCRIPT = Path(__file__).resolve().parents[1] / "bin/monitorctl"
monitor = runpy.run_path(str(SCRIPT))
control = monitor["control"]
picture = monitor["picture"]
Monitor = monitor["Monitor"]
AOC, DELL_LEFT, DELL_RIGHT = monitor["MODELS"]
READ = call("13", "getvcp", "10", "12", "14")
WARM = "VCP 10 C 20 100\nVCP 12 C 50 100\nVCP 14 CNC x00 x0b x00 x05\n"
USER = "VCP 10 C 0 100\nVCP 12 C 50 100\nVCP 14 CNC x00 x0b x00 x0b\n"
SRGB = "VCP 10 C 70 100\nVCP 12 C 50 100\nVCP 14 CNC x00 x0b x00 x01\n"
IDENTITY = "AOC-2702-0000A1B2-ABC123"
DEFAULTS = {
    "day": {"temperature": "user", "brightness": 72, "contrast": 50},
    "evening": {"temperature": "warm", "brightness": 36, "contrast": 50},
    "night": {"temperature": "warm", "brightness": 12, "contrast": 45},
}


def vcp(preset: int, brightness: int, contrast: int) -> str:
    return (
        f"VCP 10 C {brightness} 100\nVCP 12 C {contrast} 100\n"
        f"VCP 14 CNC x00 x0b x00 x{preset:02x}\n"
    )


def dell_edid(name: bytes, serial: bytes) -> bytes:
    data = bytearray(edid(serial))
    data[8:10] = b"\x10\xac"
    data[54:72] = b"\x00\x00\x00\xfc\x00" + name.ljust(13, b" ")
    return bytes(data)


def reply(code: int, value: int, maximum: int = 100, status: int = 0) -> bytes:
    body = bytes([0x6E, 0x88, 2, status, code, 0, 0, maximum, 0, value])
    return body + bytes([monitor["xor"](0x50, body)])


def edid(serial: bytes = b"ABC123\n") -> bytes:
    data = bytearray(128)
    data[:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
    data[8:10] = b"\x05\xe3"
    data[10:12] = (0x2702).to_bytes(2, "little")
    data[12:16] = (0xA1B2).to_bytes(4, "little")
    data[54:72] = b"\x00\x00\x00\xfc\x00" + b"CU34G2XP\n".ljust(13, b" ")
    data[72:90] = b"\x00\x00\x00\xff\x00" + serial.ljust(13, b" ")
    assert len(data) == 128
    return bytes(data)


class MonitorTests(unittest.TestCase):
    def setUp(self) -> None:
        self.ddc = Mock()
        self.enterContext(patch.dict(control.__globals__, ddc=self.ddc))
        self.enterContext(patch("time.sleep"))
        self.monitor = Monitor("13", IDENTITY, AOC)

    def test_connector_bus_takes_priority_over_ddc_link(self) -> None:
        drm = Path(self.enterContext(tempfile.TemporaryDirectory()))
        find = monitor["find_monitors"]
        self.assertEqual(find(drm, drm), ([], []))
        for i in (1, 2):
            port = drm / f"card0-DP-{i}"
            port.mkdir()
            (port / "edid").write_bytes(edid())
            (port / "ddc").symlink_to(drm / "i2c-4")
            (port / "i2c-17").mkdir()
            if i == 1:
                self.assertEqual(
                    find(drm, drm), ([Monitor("17", IDENTITY, AOC, "DP-1")], [])
                )
        monitors, failures = find(drm, drm)
        self.assertEqual(monitors, [])
        self.assertEqual([f.connector for f in failures], ["DP-1", "DP-2"])
        self.assertIn("same identity", failures[0].message)

    def test_monitors_behind_a_dock_are_matched_by_edid(self) -> None:
        root = Path(self.enterContext(tempfile.TemporaryDirectory()))
        drm, i2c = root / "drm", root / "i2c"
        left = dell_edid(b"DELL S2721HN\n", b"LEFT\n")
        right = dell_edid(b"DELL S2721H\n", b"RIGHT\n")
        for name, data in (
            ("DP-11", right + bytes(128)),
            ("DP-13", left),
            ("eDP-1", edid(b"")[:54] + bytes(74)),
            ("DP-9", b""),
        ):
            (drm / f"card1-{name}").mkdir(parents=True)
            (drm / f"card1-{name}/edid").write_bytes(data)
        for bus, name in (("7", "SMBus"), ("23", "DPMST"), ("24", "DPMST")):
            (i2c / f"i2c-{bus}").mkdir(parents=True)
            (i2c / f"i2c-{bus}/name").write_text(f"{name}\n")
        answers = {"/dev/i2c-23": right, "/dev/i2c-24": left}
        scan = Mock(side_effect=lambda device: answers[str(device)])
        self.enterContext(patch.dict(control.__globals__, bus_edid=scan))
        monitors, failures = monitor["find_monitors"](drm, i2c)
        self.assertEqual(failures, [])
        self.assertEqual(
            [(m.bus, m.connector, m.model, m.direct) for m in monitors],
            [("23", "DP-11", DELL_RIGHT, True), ("24", "DP-13", DELL_LEFT, True)],
        )
        answers["/dev/i2c-24"] = right
        monitors, failures = monitor["find_monitors"](drm, i2c)
        self.assertEqual(monitors, [])
        self.assertIn("2 dock buses", failures[0].message)
        self.assertIn("no display bus", failures[1].message)
        self.assertTrue(failures[1].identity.endswith("-LEFT"))
        scan.side_effect = PermissionError
        failures = monitor["find_monitors"](drm, i2c)[1]
        self.assertIn("no access to /dev/i2c-23, /dev/i2c-24", failures[0].message)

    def test_identity_comes_from_edid_vendor_product_and_serials(self) -> None:
        identity = monitor["edid_identity"]
        self.assertEqual(identity(edid()), IDENTITY)
        self.assertEqual(identity(edid(b"\n")), "AOC-2702-0000A1B2")
        self.assertEqual(identity(edid(b"a/b..c\n")), "AOC-2702-0000A1B2-abc")
        with self.assertRaisesRegex(RuntimeError, "EDID"):
            identity(edid()[:100])

    def test_cycle_reads_each_presets_own_brightness(self) -> None:
        for before, after, code, name, brightness in (
            (WARM, USER, "11", "user", 0),
            (USER, SRGB, "1", "srgb", 70),
            (SRGB, WARM, "5", "warm", 20),
        ):
            with self.subTest(name=name):
                self.ddc.reset_mock()
                self.ddc.side_effect = [before, "", after]
                state = control(self.monitor, "temp", "cycle")
                self.assertEqual(
                    (state.temperature, state.brightness), (name, brightness)
                )
                self.assertEqual(
                    self.ddc.call_args_list,
                    [READ, call("13", "--noverify", "setvcp", "14", code), READ],
                )

    def test_srgb_never_sends_brightness(self) -> None:
        self.ddc.return_value = SRGB
        with self.assertRaisesRegex(RuntimeError, "sRGB locks brightness"):
            control(self.monitor, "brightness", "+5")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_no_write_at_limit(self) -> None:
        self.ddc.return_value = USER
        control(self.monitor, "brightness", "-5")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_contrast_caps_at_100(self) -> None:
        self.ddc.side_effect = [WARM, "", WARM.replace("50 100", "100 100")]
        self.assertEqual(control(self.monitor, "contrast", "+80").contrast, 100)
        self.assertEqual(
            self.ddc.call_args_list[1], call("13", "--noverify", "setvcp", "12", "100")
        )

    def test_rejected_write_is_an_error(self) -> None:
        self.ddc.side_effect = [WARM, "", WARM]
        with self.assertRaisesRegex(RuntimeError, "monitor reports 20"):
            control(self.monitor, "brightness", "40")

    def test_missing_preset_prevents_writes(self) -> None:
        self.ddc.return_value = "VCP 10 C 20 100\nVCP 12 C 50 100\n"
        with self.assertRaisesRegex(RuntimeError, "incomplete"):
            control(self.monitor, "brightness", "30")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_invalid_arguments_never_touch_hardware(self) -> None:
        for args in (
            ["temp", "hot"],
            ["brightness", "101"],
            ["contrast"],
            ["status", "1"],
            ["brightness", "5", "6"],
            ["brightness", "A=5", "6"],
            ["brightness", "A=5", "A=6"],
            ["brightness", "A=+5"],
            ["--monitor", "A", "brightness", "A=5"],
            ["picture", "day"],
            ["picture", "apply"],
            ["picture", "apply", "noon"],
            ["picture", "save", "50"],
            ["picture", "brightness", "101"],
            ["picture", "temp", "hot"],
            ["picture", "", "day"],
        ):
            with (
                self.subTest(args=args),
                patch.object(sys, "argv", ["monitorctl", *args]),
                contextlib.redirect_stderr(io.StringIO()),
            ):
                with self.assertRaises(SystemExit) as error:
                    monitor["main"]()
                self.assertEqual(error.exception.code, 2)
        self.ddc.assert_not_called()


class PictureTests(unittest.TestCase):
    def setUp(self) -> None:
        self.ddc = Mock()
        self.enterContext(patch.dict(control.__globals__, ddc=self.ddc))
        self.enterContext(patch("time.sleep"))
        self.config = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.enterContext(patch.dict(os.environ, XDG_CONFIG_HOME=str(self.config)))
        self.store = self.config / "monitorctl" / f"{IDENTITY}.json"
        self.monitor = Monitor("13", IDENTITY, AOC, "DP-1")

    def write_store(self, profiles: object) -> None:
        self.store.parent.mkdir(parents=True)
        self.store.write_text(json.dumps({"profiles": profiles}))

    def run_main(self, *args: str) -> dict:
        runtime = self.enterContext(tempfile.TemporaryDirectory())
        out = io.StringIO()
        with (
            patch.dict(os.environ, XDG_RUNTIME_DIR=runtime),
            patch.dict(
                control.__globals__,
                find_monitors=Mock(return_value=([self.monitor], [])),
            ),
            patch.object(sys, "argv", ["monitorctl", "--json", *args]),
            patch("os.access", return_value=True),
            patch.object(Path, "exists", return_value=True),
            contextlib.redirect_stdout(out),
        ):
            monitor["main"]()
        report = json.loads(out.getvalue())
        self.assertEqual(report["failures"], [])
        self.assertEqual(len(report["monitors"]), 1)
        return report["monitors"][0]

    def test_read_reports_actual_and_default_profiles_without_writing(self) -> None:
        self.ddc.return_value = WARM
        self.assertEqual(
            self.run_main("picture"),
            {
                "temperature": "warm",
                "brightness": 20,
                "contrast": 50,
                "brightness_locked": False,
                "id": IDENTITY,
                "connector": "DP-1",
                "monitor": "AOC CU34G2XP",
                "modes": ["user", "warm", "srgb"],
                "profiles": DEFAULTS,
            },
        )
        self.assertEqual(self.ddc.call_args_list, [READ])
        self.assertFalse(self.store.parent.exists())

    def test_every_picture_command_returns_the_same_shape(self) -> None:
        keys = {
            "temperature",
            "brightness",
            "contrast",
            "brightness_locked",
            "id",
            "connector",
            "monitor",
            "modes",
            "profiles",
        }
        for args, replies in (
            (["picture"], [USER]),
            (["picture", "apply", "day"], [vcp(11, 72, 50)]),
            (["picture", "brightness", "30"], [WARM, "", vcp(5, 30, 50)]),
            (["picture", "contrast", "+5"], [WARM, "", vcp(5, 20, 55)]),
            (["picture", "save", "day"], [USER]),
            (["picture", "temp", "srgb"], [WARM, "", SRGB]),
        ):
            with self.subTest(args=args):
                self.ddc.reset_mock()
                self.ddc.side_effect = replies
                self.assertEqual(set(self.run_main(*args)), keys)
        self.assertEqual(
            self.ddc.call_args_list,
            [READ, call("13", "--noverify", "setvcp", "14", "1"), READ],
        )

    def test_plain_commands_leave_out_profiles(self) -> None:
        self.ddc.return_value = WARM
        self.assertEqual(
            self.run_main(),
            {
                "id": IDENTITY,
                "connector": "DP-1",
                "monitor": "AOC CU34G2XP",
                "temperature": "warm",
                "brightness": 20,
                "contrast": 50,
                "brightness_locked": False,
            },
        )

    def test_save_persists_actual_settings_without_hardware_writes(self) -> None:
        self.ddc.return_value = vcp(5, 18, 40)
        _, profiles = picture(self.monitor, "save", "night")
        self.assertEqual(self.ddc.call_args_list, [READ])
        expected = DEFAULTS | {
            "night": {"temperature": "warm", "brightness": 18, "contrast": 40}
        }
        self.assertEqual(profiles, expected)
        stored = json.loads(self.store.read_text())
        self.assertEqual(stored["profiles"], expected)
        self.assertEqual(stored["edid"], IDENTITY)
        self.assertEqual(list(self.store.parent.iterdir()), [self.store])
        self.ddc.reset_mock()
        self.ddc.return_value = USER
        self.assertEqual(picture(self.monitor, "status", "")[1], expected)

    def test_save_refuses_an_unknown_preset(self) -> None:
        self.ddc.return_value = vcp(2, 18, 40)
        with self.assertRaisesRegex(RuntimeError, "preset 0x02"):
            picture(self.monitor, "save", "day")
        self.assertFalse(self.store.exists())

    def test_profiles_are_stored_per_device(self) -> None:
        self.ddc.return_value = vcp(11, 90, 60)
        picture(self.monitor, "save", "day")
        other = Monitor("13", "AOC-2702-0000FFFF", AOC)
        self.assertEqual(picture(other, "status", "")[1], DEFAULTS)

    def test_failed_save_leaves_the_old_file(self) -> None:
        self.write_store({"day": DEFAULTS["day"]})
        before = self.store.read_text()
        self.ddc.return_value = USER
        with (
            patch("json.dump", side_effect=OSError("disk full")),
            self.assertRaisesRegex(OSError, "disk full"),
        ):
            picture(self.monitor, "save", "day")
        self.assertEqual(self.store.read_text(), before)
        self.assertEqual(list(self.store.parent.iterdir()), [self.store])

    def test_apply_sets_mode_then_levels_with_verification(self) -> None:
        self.ddc.side_effect = [
            vcp(1, 70, 50),
            "",
            vcp(5, 20, 50),
            "",
            vcp(5, 12, 50),
            "",
            vcp(5, 12, 45),
        ]
        state, _ = picture(self.monitor, "apply", "night")
        self.assertEqual(
            (state.temperature, state.brightness, state.contrast), ("warm", 12, 45)
        )
        self.assertEqual(
            self.ddc.call_args_list,
            [
                READ,
                call("13", "--noverify", "setvcp", "14", "5"),
                READ,
                call("13", "--noverify", "setvcp", "10", "12"),
                READ,
                call("13", "--noverify", "setvcp", "12", "45"),
                READ,
            ],
        )

    def test_apply_skips_writes_already_in_place(self) -> None:
        self.ddc.return_value = vcp(5, 36, 50)
        picture(self.monitor, "apply", "evening")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_apply_srgb_ignores_saved_brightness(self) -> None:
        self.write_store(
            {"day": {"temperature": "srgb", "brightness": 10, "contrast": 50}}
        )
        self.ddc.side_effect = [WARM, "", SRGB]
        state, _ = picture(self.monitor, "apply", "day")
        self.assertTrue(state.brightness_locked)
        self.assertEqual(
            self.ddc.call_args_list,
            [READ, call("13", "--noverify", "setvcp", "14", "1"), READ],
        )

    def test_apply_stops_when_the_mode_does_not_take(self) -> None:
        self.ddc.side_effect = [WARM, "", WARM]
        with self.assertRaisesRegex(RuntimeError, "requested temp 11"):
            picture(self.monitor, "apply", "day")
        self.assertEqual(len(self.ddc.call_args_list), 3)

    def test_bad_profile_file_is_a_clear_error_before_hardware(self) -> None:
        for profiles, message in (
            ({"noon": DEFAULTS["day"]}, "unknown profile 'noon'"),
            ({"day": {"temperature": "cool", "brightness": 1, "contrast": 1}}, "day"),
            ({"day": {"temperature": "user", "brightness": 101, "contrast": 1}}, "day"),
            (
                {"day": {"temperature": "user", "brightness": True, "contrast": 1}},
                "day",
            ),
            ([], "profiles must be an object"),
        ):
            with self.subTest(profiles=profiles):
                self.store.unlink(missing_ok=True)
                self.store.parent.mkdir(exist_ok=True)
                self.store.write_text(json.dumps({"profiles": profiles}))
                with self.assertRaisesRegex(RuntimeError, message):
                    picture(self.monitor, "status", "")
        self.store.write_text("{")
        with self.assertRaisesRegex(RuntimeError, "cannot read profiles"):
            picture(self.monitor, "apply", "day")
        self.ddc.assert_not_called()

    def test_picture_brightness_respects_srgb_lock(self) -> None:
        self.ddc.return_value = SRGB
        with self.assertRaisesRegex(RuntimeError, "sRGB locks brightness"):
            picture(self.monitor, "brightness", "40")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_matching_ignores_brightness_in_srgb(self) -> None:
        matches = monitor["matches"]
        settings = monitor["Settings"]
        srgb = {"temperature": "srgb", "brightness": 0, "contrast": 50}
        self.assertTrue(matches(settings(1, 70, 50), srgb))
        self.assertFalse(matches(settings(1, 70, 49), srgb))
        self.assertFalse(matches(settings(5, 20, 50), DEFAULTS["evening"]))
        self.assertTrue(matches(settings(5, 36, 50), DEFAULTS["evening"]))


class DockedDellTests(unittest.TestCase):
    def setUp(self) -> None:
        self.levels = {"24": {0x10: 25, 0x12: 75}, "23": {0x10: 15, 0x12: 75}}
        self.dead: set[str] = set()
        self.writes: list[tuple[str, int, int]] = []
        self.left = Monitor("24", "LEFT", DELL_LEFT, "DP-13", True)
        self.right = Monitor("23", "RIGHT", DELL_RIGHT, "DP-11", True)
        config = self.enterContext(tempfile.TemporaryDirectory())
        self.ddcutil = Mock()
        self.enterContext(patch("time.sleep"))
        self.enterContext(
            patch.dict(os.environ, XDG_CONFIG_HOME=config, XDG_RUNTIME_DIR=config)
        )
        self.enterContext(
            patch.dict(
                control.__globals__,
                ddc=self.ddcutil,
                direct_read=self.read,
                direct_write=self.write,
                find_monitors=lambda: ([self.right, self.left], []),
            )
        )

    def read(self, bus: str, code: str) -> int:
        if bus in self.dead:
            raise OSError("no reply")
        return self.levels[bus][int(code, 16)]

    def write(self, bus: str, code: str, value: int) -> None:
        self.writes.append((bus, int(code, 16), value))
        self.levels[bus][int(code, 16)] = value

    def run_main(self, *args: str) -> dict:
        out = io.StringIO()
        with (
            patch.object(sys, "argv", ["monitorctl", "--json", *args]),
            patch("os.access", return_value=True),
            patch.object(Path, "exists", return_value=True),
            contextlib.redirect_stdout(out),
        ):
            monitor["main"]()
        return json.loads(out.getvalue())

    def test_read_covers_both_without_color_controls(self) -> None:
        report = self.run_main("picture")
        self.assertEqual([m["id"] for m in report["monitors"]], ["RIGHT", "LEFT"])
        for row in report["monitors"]:
            self.assertEqual((row["modes"], row["temperature"]), ([], None))
            self.assertEqual(row["profiles"]["day"]["brightness"], row["brightness"])
            self.assertEqual(set(row["profiles"]["day"]), {"brightness", "contrast"})
        self.assertEqual(self.writes, [])
        self.ddcutil.assert_not_called()

    def test_steps_keep_the_difference_and_ids_take_their_own_level(self) -> None:
        self.run_main("brightness", "+10")
        self.assertEqual(sorted(self.writes), [("23", 0x10, 25), ("24", 0x10, 35)])
        self.writes.clear()
        self.run_main("picture", "brightness", "LEFT=40", "RIGHT=30")
        self.assertEqual(sorted(self.writes), [("23", 0x10, 30), ("24", 0x10, 40)])

    def test_selection_by_id_or_connector(self) -> None:
        for selector in ("LEFT", "DP-13"):
            with self.subTest(selector=selector):
                self.writes.clear()
                self.levels["24"][0x10] = 25
                report = self.run_main(
                    "--monitor", selector, "picture", "apply", "night"
                )
                self.assertEqual([m["id"] for m in report["monitors"]], ["LEFT"])
                self.assertEqual({bus for bus, _, _ in self.writes}, {"24"})
        with self.assertRaisesRegex(RuntimeError, "monitor DP-4 is not available"):
            self.run_main("--monitor", "DP-4", "status")
        with self.assertRaisesRegex(RuntimeError, "GONE is not available"):
            self.run_main("brightness", "GONE=5", "LEFT=5")

    def test_save_then_apply_uses_each_monitors_own_levels(self) -> None:
        self.levels["24"][0x10], self.levels["23"][0x10] = 60, 50
        self.run_main("picture", "save", "day")
        self.assertEqual(self.writes, [])
        self.run_main("picture", "apply", "night")
        self.run_main("picture", "apply", "day")
        self.assertEqual(self.levels["24"], {0x10: 60, 0x12: 75})
        self.assertEqual(self.levels["23"], {0x10: 50, 0x12: 75})

    def test_one_silent_monitor_does_not_block_the_other(self) -> None:
        self.dead = {"24"}
        report = self.run_main("picture", "brightness", "LEFT=40", "RIGHT=30")
        self.assertEqual([m["brightness"] for m in report["monitors"]], [30])
        self.assertEqual(
            report["failures"],
            [
                {
                    "id": "LEFT",
                    "monitor": "Dell S2721HN",
                    "connector": "DP-13",
                    "error": "no reply",
                }
            ],
        )
        self.dead = {"23", "24"}
        with self.assertRaisesRegex(RuntimeError, "DP-11.*DP-13"):
            self.run_main("picture")

    def test_a_monitor_without_a_bus_does_not_block_the_other(self) -> None:
        lost = monitor["Failure"]("DP-13", DELL_LEFT, "no display bus", "LEFT")
        with patch.dict(
            control.__globals__, find_monitors=lambda: ([self.right], [lost])
        ):
            report = self.run_main("picture", "brightness", "LEFT=40", "RIGHT=30")
            self.assertEqual([m["id"] for m in report["monitors"]], ["RIGHT"])
            self.assertEqual([f["id"] for f in report["failures"]], ["LEFT"])
            report = self.run_main("--monitor", "RIGHT", "picture", "apply", "day")
            self.assertEqual(report["failures"], [])

    def test_total_failure_still_reports_json(self) -> None:
        self.dead = {"24"}
        out = io.StringIO()
        with (
            patch.object(
                sys, "argv", ["monitorctl", "--json", "picture", "contrast", "LEFT=40"]
            ),
            patch("os.access", return_value=True),
            patch.object(Path, "exists", return_value=True),
            contextlib.redirect_stdout(out),
            self.assertRaisesRegex(RuntimeError, "DP-13.*no reply"),
        ):
            monitor["main"]()
        report = json.loads(out.getvalue())
        self.assertEqual(report["monitors"], [])
        self.assertEqual([f["id"] for f in report["failures"]], ["LEFT"])

    def test_color_presets_are_refused(self) -> None:
        with self.assertRaisesRegex(RuntimeError, "switchable color presets"):
            self.run_main("temp", "warm")
        self.assertEqual(self.writes, [])


class DirectDdcTests(unittest.TestCase):
    def setUp(self) -> None:
        self.transfer = Mock()
        self.enterContext(patch.dict(control.__globals__, i2c_transfer=self.transfer))
        self.enterContext(patch("time.sleep"))
        self.enterContext(patch("os.open", return_value=9))
        self.enterContext(patch("os.close"))

    def test_packets_match_captured_traffic(self) -> None:
        self.transfer.side_effect = [b"", bytes.fromhex("6e88020010000064000fcf")]
        self.assertEqual(monitor["direct_read"]("23", "10"), 15)
        self.assertEqual(
            self.transfer.call_args_list[0], call(9, 0x37, bytes.fromhex("51820110ac"))
        )
        self.transfer.side_effect = None
        monitor["direct_write"]("23", "10", 16)
        self.transfer.assert_called_with(9, 0x37, bytes.fromhex("5184031000 10b8"))

    def test_read_retries_bad_replies(self) -> None:
        damaged = bytearray(reply(0x10, 40))
        damaged[9] = 41
        self.transfer.side_effect = [
            b"",
            bytes(damaged),
            OSError("busy"),
            b"",
            reply(0x10, 40),
        ]
        self.assertEqual(monitor["direct_read"]("23", "10"), 40)

    def test_read_gives_up_with_the_cause(self) -> None:
        for answer, message in (
            (bytes(11), "unreadable"),
            (reply(0x12, 40), "refused"),
            (reply(0x10, 40, status=1), "refused"),
            (reply(0x10, 40, maximum=80), "ends at 80"),
        ):
            with (
                self.subTest(message=message),
                self.assertRaisesRegex(RuntimeError, message),
            ):
                self.transfer.side_effect = [b"", answer] * 5
                monitor["direct_read"]("23", "10")


if __name__ == "__main__":
    unittest.main()
