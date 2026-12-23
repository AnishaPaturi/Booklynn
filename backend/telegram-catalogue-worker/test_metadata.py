import unittest
from metadata import parse_metadata

class MetadataTests(unittest.TestCase):
    def test_labelled_post(self):
        book = parse_metadata("Title: Example Book\nAuthor: Jane Doe\nSeries: Example Series\nBlurb: First line\nSecond line")
        self.assertEqual(book.title, "Example Book")
        self.assertEqual(book.author, "Jane Doe")
        self.assertEqual(book.series, "Example Series")
        self.assertEqual(book.description, "First line\nSecond line")

    def test_normalized_identity(self):
        a = parse_metadata("Title: Example Book\nAuthor: Jane Doe")
        b = parse_metadata("Book Title: EXAMPLE   BOOK\nWritten By: jane doe")
        self.assertEqual(a.identity_key, b.identity_key)

    def test_series_number(self):
        book = parse_metadata("Title: Example\nAuthor: Jane Doe\nSeries: Example Series\nSeries Number: 2.5")
        self.assertEqual(book.series_number, "2.5")

    def test_invalid_series_number(self):
        book = parse_metadata("Title: Example\nAuthor: Jane Doe\nSeries Number: unknown")
        self.assertIsNone(book.series_number)

    def test_missing_author(self):
        self.assertIsNone(parse_metadata("Title: Example Book"))

    def test_ambiguous_post(self):
        self.assertIsNone(parse_metadata("Title: First\nTitle: Second\nAuthor: Jane Doe"))

    def test_unstructured_post(self):
        self.assertIsNone(parse_metadata("Welcome to our catalogue"))

if __name__ == "__main__":
    unittest.main()
