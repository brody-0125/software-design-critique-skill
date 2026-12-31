"""Compare an implementation with a slow but obvious one. Replace the function and the strategies."""
from hypothesis import given, settings, strategies as st

def search(a, key):
    lo, hi = 0, len(a)
    while lo < hi:
        m = (lo + hi) // 2
        if a[m] < key: lo = m + 1
        else: hi = m
    return lo < len(a) and a[lo] == key

@settings(max_examples=1000)
@given(st.lists(st.integers(-5, 5)).map(sorted), st.integers(-6, 6))
def test_matches_reference(a, key):
    assert search(a, key) == (key in a)

if __name__ == '__main__':
    test_matches_reference(); print('no counterexample in 1000 examples')
