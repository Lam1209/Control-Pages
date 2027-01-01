// Thử phần xếp lưới: cc -I Sources Tests/luoi.c Sources/CPGrid.c && ./a.out
#include "CPGrid.h"
#include <stdio.h>
#include <stdlib.h>

static int failures;
#define CHECK(condition) do { if (!(condition)) { printf("SAI dòng %d: %s\n", __LINE__, #condition); failures++; } } while (0)

static bool valid(const CPCell *c, int n) {
	for (int i = 0; i < n; i++) {
		if (!cp_cell_inside(c[i])) return false;
		for (int j = 0; j < i; j++) if (cp_cell_overlap(c[i], c[j])) return false;
	}
	return true;
}

int main(void) {
	// Bố cục trong video mẫu
	CPCell c[] = {{0,0,4,1},{2,1,2,2},{0,2,1,1},{1,2,1,1},{0,3,2,1},{2,3,1,2},{3,3,1,2},{0,4,1,1},{1,4,1,1},{0,5,2,1}};
	int n = sizeof c / sizeof *c;
	CHECK(valid(c, n));

	CHECK(cp_grid_place(c, n, 2, (CPCell){0, 1, 1, 1}));  // dời vào chỗ trống: không ai phải nhường
	CHECK(valid(c, n) && c[2].y == 1 && c[3].y == 2);

	CHECK(cp_grid_place(c, n, 1, (CPCell){0, 1, 2, 2}));  // ô 2x2 đè lên hai ô nhỏ
	CHECK(valid(c, n) && c[1].x == 0 && c[1].y == 1);

	CPCell before = c[0];
	CHECK(!cp_grid_place(c, n, 0, (CPCell){1, 0, 4, 1}));  // tràn lề phải: giữ nguyên
	CHECK(c[0].x == before.x);

	CPCell found, full[] = {{0,0,4,8}};
	CHECK(!cp_grid_find(full, 1, 1, 1, 0, 0, &found));
	CHECK(!cp_grid_place((CPCell[]){{0,0,4,7},{0,7,1,1},{1,7,3,1}}, 3, 1, (CPCell){0, 0, 1, 1}));

	// Dời ngẫu nhiên rất nhiều lần: không bao giờ được chồng lên nhau hay lọt ra ngoài, và không ô nào bị đổi cỡ ngoài ý muốn.
	srand(7);
	int ok = 0;
	for (int k = 0; k < 200000; k++) {
		int i = rand() % n;
		CPCell t = {rand() % 4, rand() % 8, c[i].w, c[i].h}, old[16];
		for (int j = 0; j < n; j++) old[j] = c[j];
		if (cp_grid_place(c, n, i, t)) { ok++; CHECK(c[i].x == t.x && c[i].y == t.y); }
		if (!valid(c, n)) { CHECK(!"chồng lên nhau"); break; }
		for (int j = 0; j < n; j++) CHECK(c[j].w == old[j].w && c[j].h == old[j].h);
		if (failures > 5) break;
	}
	printf("%d lần dời được, %d lỗi\n", ok, failures);
	return failures != 0;
}
