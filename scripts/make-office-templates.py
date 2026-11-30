#!/usr/bin/env python3
"""Generate the blank Office templates in Templates/.

Needs: pip install python-docx openpyxl python-pptx
(`make templates` does this in a throwaway virtualenv.)
"""
import sys
from pathlib import Path

from docx import Document
from docx.shared import Cm
from openpyxl import Workbook
from pptx import Presentation
from pptx.util import Emu

out = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).parent.parent / "Templates")

# Word: one empty paragraph, A4 with 2.54 cm margins.
doc = Document()
for s in doc.sections:
    s.page_width, s.page_height = Cm(21), Cm(29.7)
    s.left_margin = s.right_margin = s.top_margin = s.bottom_margin = Cm(2.54)
doc.save(out / "Word Document.docx")

# Excel: a single empty "Sheet1".
wb = Workbook()
wb.active.title = "Sheet1"
wb.save(out / "Excel Workbook.xlsx")

# PowerPoint: 16:9, no slides (same as Windows' blank "New ▸ Presentation").
prs = Presentation()
prs.slide_width, prs.slide_height = Emu(12192000), Emu(6858000)
prs.save(out / "PowerPoint Presentation.pptx")

for f in sorted(out.iterdir()):
    print(f"{f.stat().st_size:>8}  {f.name}")
