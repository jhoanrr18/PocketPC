import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import pc_agent.main as agent


class PackagingTests(unittest.TestCase):
    def test_frozen_agent_stores_data_beside_executable(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            executable = Path(temporary_directory) / "PocketPCAgent.exe"
            with (
                patch.object(agent.sys, "frozen", True, create=True),
                patch.object(agent.sys, "executable", str(executable)),
            ):
                data_directory = agent._data_directory()

            # Windows runners can expose TEMP through an 8.3 alias.
            self.assertTrue(data_directory.samefile(executable.parent))


if __name__ == "__main__":
    unittest.main()
