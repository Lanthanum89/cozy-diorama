def scale2x(rows, empty="."):
    """Doubles pixel art, rounding off the diagonal steps (the Scale2x method)."""
    def at(x, y):
        return rows[y][x] if 0 <= y < len(rows) and 0 <= x < len(rows[0]) else empty

    result = []
    for y in range(len(rows)):
        top, bottom = "", ""
        for x in range(len(rows[0])):
            here, up, down, left, right = at(x, y), at(x, y - 1), at(x, y + 1), at(x - 1, y), at(x + 1, y)
            top += up if left == up and left != down and up != right else here
            top += right if up == right and up != left and right != down else here
            bottom += left if down == left and down != right and left != up else here
            bottom += down if right == down and right != up and down != left else here
        result += [top, bottom]
    return result
