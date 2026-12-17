"""Adjust the web build of TinyASR without touching the Apple sources."""
from pathlib import Path
source=Path('.build/asr-web/session.rs')
code=source.read_text()
pattern='let refresh = if self.opt.low_cpu { REFRESH * 2 } else { REFRESH };'
if code.count(pattern)!=1:
    raise SystemExit('Check TinyASR refresh scheduling after upgrading upstream')
# Preserve the fast initial response. Once speech is visible, leave more time
# between full re-decodes. This does not change the final beam, VAD or commits.
code=code.replace(pattern,'''let refresh = if self.opt.low_cpu && self.full_at > 0 { REFRESH * 2 } else { REFRESH };''')
source.write_text(code)
