"""Local-only transcription. Model downloaded separately during installation."""
import json, os, sys
os.environ['HF_HUB_OFFLINE']='1'
os.environ['HF_HUB_DISABLE_TELEMETRY']='1'
from faster_whisper import WhisperModel
model=WhisperModel(sys.argv[1],device='cpu',compute_type='int8',cpu_threads=4,local_files_only=True)
segments, info=model.transcribe(sys.argv[2],language='en',beam_size=5,vad_filter=True,condition_on_previous_text=False)
text=' '.join(s.text.strip() for s in segments).strip()
if not text: raise SystemExit('No speech detected. Review the original recording.')
print(json.dumps({'text':text}))
