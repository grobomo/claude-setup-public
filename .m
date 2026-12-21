tools/heal-user-manager	Manager Reexecute	Manager Reload
tools/deploy-main	if ! um=$($PROBE_CMD 2>&1); then	if false; then
tools/run-live-checks	if was_ok and not probe_ok():	if False:
tools/heal-user-manager	  *[Rr]efused*|*"Failed to connect"*) ;;	  *) ;;
tools/deploy-main	ALARM_CMD=$ALARM_CMD "$HEAL"	: "$HEAL"
