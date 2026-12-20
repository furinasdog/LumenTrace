import unittest
import release


class VersionTests(unittest.TestCase):
    def test_publication_boundary(self):
        for version in ("0.2.16", "0.2.17", "0.2.17-alpha"):
            self.assertFalse(release.eligible(version))
        for version in ("0.2.18", "0.2.18-alpha", "0.3.0", "1.0.0"):
            self.assertTrue(release.eligible(version))
        with self.assertRaises(ValueError):
            release.eligible("0.3.0/other")
