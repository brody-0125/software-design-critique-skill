"""Compare an implementation with a slow but obvious one. Replace the function and the strategies."""
from hypothesis import given, settings, strategies as st

def search(a, key):
    lo, hi = 0, len(a)
    while lo < hi:
        m = (lo + hi) // 2
        if a[m] < key: lo = m + 1
        else: hi = m
    return lo < len(a) and a[lo] == key

MAX_EXAMPLES = 1000

@settings(max_examples=MAX_EXAMPLES)
@given(st.lists(st.integers(-5, 5)).map(sorted), st.integers(-6, 6))
def test_matches_reference(a, key):
    # Python -O removes an assert statement, including the call to search.
    if search(a, key) != (key in a):
        raise AssertionError("search disagrees with membership")

if __name__ == '__main__':
    test_matches_reference()
    print(f'no counterexample found (configured max_examples={MAX_EXAMPLES})')
