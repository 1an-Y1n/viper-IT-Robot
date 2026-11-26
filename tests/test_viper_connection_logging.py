import sys
import unittest
from pathlib import Path
from unittest.mock import patch

LIBRARY_DIR = Path(__file__).resolve().parents[1] / "lib" / "Viper"
sys.path.insert(0, str(LIBRARY_DIR))

from ViperGnmi import ViperGnmi
from ViperSSH import ViperSSH


class ConnectionLoggingTest(unittest.TestCase):
    def test_ssh_connect_redacts_password_from_robot_logs(self):
        setting = {
            "name": "test",
            "host": "dut",
            "port": 22,
            "username": "user",
            "password": "do-not-log-this",
            "timeout": 10,
        }
        client = ViperSSH()
        with (
            patch.object(client, "_check_robot_variable"),
            patch.object(client, "_check_level"),
            patch.object(client, "_open_session"),
            patch("ViperSSH.logger.write") as write,
            patch("ViperSSH.logger.console") as console,
        ):
            client.connect(setting, level="ROOT")

        log_output = repr(write.call_args_list) + repr(console.call_args_list)
        self.assertNotIn(setting["password"], log_output)
        self.assertIn("<redacted>", log_output)
        self.assertEqual(setting["password"], "do-not-log-this")

    def test_gnmi_connect_redacts_password_from_robot_logs(self):
        ssh_setting = {
            "name": "test",
            "host": "dut",
            "port": 22,
            "username": "user",
            "password": "do-not-log-this",
            "timeout": 10,
        }
        gnmi_setting = {"name": "test", "host": "dut", "port": 9339}
        client = ViperGnmi()
        with (
            patch.object(client, "_check_robot_variable"),
            patch.object(client, "_open_session"),
            patch("ViperGnmi.logger.write") as write,
            patch("ViperGnmi.logger.console") as console,
        ):
            client.connect(ssh_setting, gnmi_setting)

        log_output = repr(write.call_args_list) + repr(console.call_args_list)
        self.assertNotIn(ssh_setting["password"], log_output)
        self.assertIn("<redacted>", log_output)
        self.assertEqual(ssh_setting["password"], "do-not-log-this")
