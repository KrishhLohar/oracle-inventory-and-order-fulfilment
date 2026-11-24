"""Use two real Oracle sessions and confirm the second waits for the first."""
import os
import re
import subprocess
from time import monotonic, sleep
from uuid import uuid4

DOCKER = os.environ.get("ORACLE_DOCKER", "docker")
CONTEXT = os.environ.get("ORACLE_DOCKER_CONTEXT", "colima-major-oracle")
CONTAINER = os.environ.get("ORACLE_CONTAINER", "portfolio-oracle-db")
PASSWORD = os.environ["FUL_OWNER_PASSWORD"]
if not re.fullmatch(r"[A-Za-z0-9_!#%+-]{12,80}", PASSWORD):
    raise SystemExit("Provide the test schema password using the supported character set.")

COMMAND = [DOCKER, "--context", CONTEXT, "exec", "-i", CONTAINER, "sqlplus", "-s"]
OWNER = COMMAND + ["/nolog"]
SYS = COMMAND + ["/", "as", "sysdba"]
OPEN = f"""whenever sqlerror exit sql.sqlcode rollback
set echo off verify off feedback off serveroutput on
connect ful_owner/"{PASSWORD}"@//localhost:1521/FREEPDB1
"""
TAG = "R" + uuid4().hex[:12].upper()
SYS_HEADER = "whenever sqlerror exit sql.sqlcode rollback\nset feedback off heading off pagesize 0\n"


def run(command, sql):
    output = subprocess.run(command, input=sql, text=True, capture_output=True, timeout=12)
    if output.returncode != 0 or "ORA-" in output.stdout:
        raise RuntimeError((output.stdout + output.stderr).replace(PASSWORD, "<redacted>"))
    return output.stdout.strip()


def ready(predicate):
    deadline = monotonic() + 15
    while monotonic() < deadline:
        statement = f"select count(*) from v$session where action='{TAG}' and {predicate};"
        found = run(SYS, SYS_HEADER + statement + "\nexit\n")
        if any(line.strip() == "1" for line in found.splitlines()):
            return
        sleep(0.2)
    raise AssertionError("Expected Oracle session state was not observed.")


def start():
    return subprocess.Popen(OWNER, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True)


def send(process, sql):
    process.stdin.write(sql)
    process.stdin.flush()


def finish(process):
    output, _ = process.communicate(timeout=12)
    if process.returncode or "ORA-" in output:
        raise RuntimeError(output.replace(PASSWORD, "<redacted>"))


def main():
    run(OWNER, OPEN + f"@/tmp/ful-tests/race_setup.sql {TAG}\n")
    with start() as first, start() as second:
        try:
            first_sql = f"""begin
  fulfilment.add_line('{TAG}-LINEA','tester','Contested reservation','{TAG}-A',1,'{TAG}','{TAG}',1);
  dbms_application_info.set_module('FUL_RACE_A','{TAG}');
end;
/
"""
            send(first, OPEN + first_sql)
            ready("module='FUL_RACE_A'")
            second_sql = f"""begin
  dbms_application_info.set_module('FUL_RACE_B','{TAG}');
  fulfilment.add_line('{TAG}-LINEB','tester','Contested reservation','{TAG}-B',1,'{TAG}','{TAG}',1);
end;
/
commit;
exit
"""
            send(second, OPEN + second_sql)
            ready("module='FUL_RACE_B' and blocking_session_status='VALID'")
            print("Observed session B blocked by a valid Oracle blocking session.", flush=True)
            send(first, "commit;\nexit\n")
            finish(first)
            finish(second)
        finally:
            for process in (first, second):
                if process.poll() is None:
                    if process.stdin and not process.stdin.closed:
                        process.stdin.close()
                    process.terminate()
    print(run(OWNER, OPEN + f"@/tmp/ful-tests/race_assert.sql {TAG}\n"))


if __name__ == "__main__":
    main()
