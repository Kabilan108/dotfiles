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

    def test_connector_bus_takes_priority_over_ddc_link(self) -> None:
        drm = Path(self.enterContext(tempfile.TemporaryDirectory()))
        find = monitor["find_monitor"]
        with self.assertRaisesRegex(RuntimeError, "found 0"):
            find(drm)
        for i in (1, 2):
            port = drm / f"card0-DP-{i}"
            port.mkdir()
            (port / "edid").write_bytes(edid())
            (port / "ddc").symlink_to(drm / "i2c-4")
            (port / "i2c-17").mkdir()
            if i == 1:
                self.assertEqual(find(drm), Monitor("17", IDENTITY))
        with self.assertRaisesRegex(RuntimeError, "found 2"):
            find(drm)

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
                state = control("13", "temp", "cycle")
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
            control("13", "brightness", "+5")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_no_write_at_limit(self) -> None:
        self.ddc.return_value = USER
        control("13", "brightness", "-5")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_contrast_caps_at_100(self) -> None:
        self.ddc.side_effect = [WARM, "", WARM.replace("50 100", "100 100")]
        self.assertEqual(control("13", "contrast", "+80").contrast, 100)
        self.assertEqual(
            self.ddc.call_args_list[1], call("13", "--noverify", "setvcp", "12", "100")
        )

    def test_rejected_write_is_an_error(self) -> None:
        self.ddc.side_effect = [WARM, "", WARM]
        with self.assertRaisesRegex(RuntimeError, "monitor reports 20"):
            control("13", "brightness", "40")

    def test_missing_preset_prevents_writes(self) -> None:
        self.ddc.return_value = "VCP 10 C 20 100\nVCP 12 C 50 100\n"
        with self.assertRaisesRegex(RuntimeError, "incomplete"):
            control("13", "brightness", "30")
        self.assertEqual(self.ddc.call_args_list, [READ])

    def test_invalid_arguments_never_touch_hardware(self) -> None:
        for args in (
            ["temp", "hot"],
            ["brightness", "101"],
            ["contrast"],
            ["status", "1"],
            ["brightness", "5", "6"],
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
        self.monitor = Monitor("13", IDENTITY)

    def write_store(self, profiles: object) -> None:
        self.store.parent.mkdir(parents=True)
        self.store.write_text(json.dumps({"profiles": profiles}))

    def run_main(self, *args: str) -> dict:
        runtime = self.enterContext(tempfile.TemporaryDirectory())
        out = io.StringIO()
        with (
            patch.dict(os.environ, XDG_RUNTIME_DIR=runtime),
            patch.dict(
                control.__globals__, find_monitor=Mock(return_value=self.monitor)
            ),
            patch.object(sys, "argv", ["monitorctl", "--json", *args]),
            patch("os.access", return_value=True),
            patch.object(Path, "exists", return_value=True),
            contextlib.redirect_stdout(out),
        ):
            monitor["main"]()
        return json.loads(out.getvalue())

    def test_read_reports_actual_and_default_profiles_without_writing(self) -> None:
        self.ddc.return_value = WARM
        self.assertEqual(
            self.run_main("picture"),
            {
                "temperature": "warm",
                "brightness": 20,
                "contrast": 50,
                "brightness_locked": False,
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

    def test_existing_commands_keep_their_json(self) -> None:
        self.ddc.return_value = WARM
        self.assertEqual(
            self.run_main(),
            {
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
        self.assertEqual(picture(self.monitor, "", "")[1], expected)

    def test_save_refuses_an_unknown_preset(self) -> None:
        self.ddc.return_value = vcp(2, 18, 40)
        with self.assertRaisesRegex(RuntimeError, "preset 0x02"):
            picture(self.monitor, "save", "day")
        self.assertFalse(self.store.exists())

    def test_profiles_are_stored_per_device(self) -> None:
        self.ddc.return_value = vcp(11, 90, 60)
        picture(self.monitor, "save", "day")
        other = Monitor("13", "AOC-2702-0000FFFF")
        self.assertEqual(picture(other, "", "")[1], DEFAULTS)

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
                    picture(self.monitor, "", "")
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


if __name__ == "__main__":
    unittest.main()
