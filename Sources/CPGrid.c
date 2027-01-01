#include "CPGrid.h"
#include <string.h>

bool cp_cell_overlap(CPCell a, CPCell b) {
	return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
}

bool cp_cell_inside(CPCell c) {
	return c.w > 0 && c.h > 0 && c.x >= 0 && c.y >= 0 && c.x + c.w <= CP_COLS && c.y + c.h <= CP_ROWS;
}

static bool is_free(const CPCell *cells, int count, CPCell c) {
	for (int i = 0; i < count; i++) {
		if (cells[i].w > 0 && cp_cell_overlap(cells[i], c)) return false;
	}
	return true;
}

bool cp_grid_find(const CPCell *cells, int count, int w, int h, int nearX, int nearY, CPCell *out) {
	int best = -1;
	for (int y = 0; y + h <= CP_ROWS; y++) {
		for (int x = 0; x + w <= CP_COLS; x++) {
			CPCell c = {x, y, w, h};
			if (!is_free(cells, count, c)) continue;
			int dx = x - nearX, dy = y - nearY;
			int distance = dx * dx + dy * dy;
			if (best < 0 || distance < best) {
				best = distance;
				*out = c;
			}
		}
	}
	return best >= 0;
}

bool cp_grid_place(CPCell *cells, int count, int index, CPCell target) {
	if (count > CP_MAX_ITEMS || index < 0 || index >= count || !cp_cell_inside(target)) return false;
	CPCell result[CP_MAX_ITEMS];
	int moved[CP_MAX_ITEMS], movedCount = 0;
	memcpy(result, cells, sizeof(CPCell) * (size_t)count);
	result[index] = target;
	for (int i = 0; i < count; i++) {
		if (i == index || cells[i].w <= 0 || !cp_cell_overlap(cells[i], target)) continue;
		moved[movedCount++] = i;
		result[i].w = 0;  // tạm coi như trống
	}
	// Ô to xếp trước, vì ô nhỏ dễ tìm chỗ hơn.
	for (int a = 1; a < movedCount; a++) {
		for (int b = a; b > 0; b--) {
			CPCell p = cells[moved[b - 1]], q = cells[moved[b]];
			if (p.w * p.h >= q.w * q.h) break;
			int t = moved[b]; moved[b] = moved[b - 1]; moved[b - 1] = t;
		}
	}
	for (int k = 0; k < movedCount; k++) {
		CPCell old = cells[moved[k]], found;
		if (!cp_grid_find(result, count, old.w, old.h, old.x, old.y, &found)) return false;
		result[moved[k]] = found;
	}
	memcpy(cells, result, sizeof(CPCell) * (size_t)count);
	return true;
}
