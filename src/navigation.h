#pragma once
// Read a command in a terminal. Arrow keys return "UP" or "DOWN"; an empty
// line selects the highlighted item. The terminal mode is restored on return.
char *readNavigationCommand(void);
