// Lưới nút 4 cột: phần tính toán thuần C, không đụng giao diện, nên chạy thử được trên mọi máy.
#ifndef CPGRID_H
#define CPGRID_H
#include <stdbool.h>

#define CP_COLS 4
#define CP_ROWS 8
#define CP_MAX_ITEMS 64

typedef struct { int x, y, w, h; } CPCell;

bool cp_cell_overlap(CPCell a, CPCell b);
bool cp_cell_inside(CPCell c);

// Tìm chỗ trống gần (nearX, nearY) nhất cho ô w x h. Trả về false nếu hết chỗ.
bool cp_grid_find(const CPCell *cells, int count, int w, int h, int nearX, int nearY, CPCell *out);

// Đặt ô index vào target (đổi chỗ hoặc đổi cỡ). Ô nào bị đè thì dời sang chỗ trống gần nhất, các ô khác đứng yên.
// Trả về false và không đổi gì nếu không đủ chỗ.
bool cp_grid_place(CPCell *cells, int count, int index, CPCell target);

#endif
