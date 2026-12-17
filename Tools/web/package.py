"""Former packaging entry point. Builds the site into .build/mobile and the zip
.build/Habla-Web.zip (shared outputs). For other targets call site.py directly."""
import subprocess, sys
from pathlib import Path
here=Path(__file__).resolve().parent
sys.exit(subprocess.call([sys.executable,str(here/'site.py'),'--out','.build/mobile','--zip','.build/Habla-Web.zip',*sys.argv[1:]],cwd=here.parents[1]))
