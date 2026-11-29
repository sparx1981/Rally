#!/bin/bash
# Run the automatic test on a desktop build, restarting after a crash until every scenario has been played.
# usage: tools/autotest.sh [quick|full|soak]     Report: user://autotest_report.txt, crash logs: user://autotest_crash_N.log
suite=${1:-full}
for attempt in 1 2 3 4 5 6 7 8 9 10 11 12 13; do
	xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --resolution 1280x720 --path "$(dirname "$0")/.." -- --autotest=$suite
	code=$?
	if [ $code -eq 0 ] || [ $code -eq 1 ]; then exit $code; fi   # 0 clean, 1 finished with problems; anything else = crashed, run again to resume
done
