import unittest

from review import CHUNK, match_length


class MatchLengthTest(unittest.TestCase):
    def test_related_questions_recompute_the_partial_block(self):
        shared = tuple(range(CHUNK + 312))
        saved = (*shared, -1, -2)
        prompt = [*shared, -3, -4]
        assert match_length(prompt, saved) == CHUNK

    def test_can_reuse_multiple_complete_blocks(self):
        shared = tuple(range(2 * CHUNK))
        assert match_length([*shared, -1], shared) == 2 * CHUNK

    def test_final_prompt_token_cannot_complete_a_reused_block(self):
        prompt = list(range(2 * CHUNK))
        saved = (*prompt, -1)
        assert match_length(prompt, saved) == CHUNK

    def test_match_shorter_than_one_block_is_a_miss(self):
        shared = tuple(range(CHUNK - 1))
        assert match_length([*shared, -1], shared) == 0
