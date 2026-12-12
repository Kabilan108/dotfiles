import contextlib
import io
import runpy
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, call, patch

SCRIPT = Path(__file__).resolve().parents[1] / "bin/monitorctl"
monitor = runpy.run_path(str(SCRIPT))
control = monitor["control"]
READ = call("13", "getvcp", "10", "12", "14")
WARM = "VCP 10 C 20 100\nVCP 12 C 50 100\nVCP 14 CNC x00 x0b x00 x05\n"
USER = "VCP 10 C 0 100\nVCP 12 C 50 100\nVCP 14 CNC x00 x0b x00 x0b\n"
SRGB = "VCP 10 C 70 100\nVCP 12 C 50 100\nVCP 14 CNC x00 x0b x00 x01\n"


class MonitorTests(unittest.TestCase):
    def setUp(self) -> None:
        self.ddc = Mock()
        self.enterContext(patch.dict(control.__globals__, ddc=self.ddc))
        self.enterContext(patch("time.sleep"))

    def test_connector_bus_takes_priority_over_ddc_link(self) -> None:
        drm = Path(self.enterContext(tempfile.TemporaryDirectory()))
        find = monitor["monitor_bus"]
        with self.assertRaisesRegex(RuntimeError, "found 0"):
            find(drm)
        for i in (1, 2):
            port = drm / f"card0-DP-{i}"
            port.mkdir()
            (port / "edid").write_bytes(
                bytes(8) + b"\x05\xe3\x00\x00\x00\xfc\x00CU34G2XP\n"
            )
            (port / "ddc").symlink_to(drm / "i2c-4")
            (port / "i2c-17").mkdir()
            if i == 1:
                self.assertEqual(find(drm), "17")
        with self.assertRaisesRegex(RuntimeError, "found 2"):
            find(drm)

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
        ):
            with (
                patch.object(sys, "argv", ["monitorctl", *args]),
                contextlib.redirect_stderr(io.StringIO()),
            ):
                with self.assertRaises(SystemExit) as error:
                    monitor["main"]()
                self.assertEqual(error.exception.code, 2)
        self.ddc.assert_not_called()
