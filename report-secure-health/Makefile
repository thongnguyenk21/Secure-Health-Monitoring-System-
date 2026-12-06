# Build the SHM report. Run from anywhere:  make -C report/shm pdf
SHELL   := /bin/bash
HERE    := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
CH      := $(sort $(wildcard $(HERE)chapters/[0-9][0-9]-*.md))
BUILD   := $(HERE)build
FIGS_MMD:= $(wildcard $(HERE)figures/*.mmd)
FIGS_PNG:= $(FIGS_MMD:.mmd=.png)
# xelatex needs fonts; TeX bin is not always on PATH
export PATH := /Library/TeX/texbin:/opt/homebrew/bin:$(PATH)

# Chapters are read from chapters/ so ../figures/x.png resolves; Images/ resolved via resource-path.
PANDOC_COMMON := --from markdown+pipe_tables+grid_tables+raw_tex+implicit_figures+tex_math_dollars \
  --resource-path=$(HERE)chapters:$(HERE)figures:$(HERE)..:$(HERE)

.PHONY: pdf docx figures clean
pdf: $(BUILD)/report.pdf
docx: $(BUILD)/report.docx

# Optional: render figures/*.mmd to PNG with mermaid-cli (mmdc). Already-rendered PNGs are used as is.
figures: $(FIGS_PNG)
$(HERE)figures/%.png: $(HERE)figures/%.mmd
	mmdc -i $< -o $@ -s 3 -b white

# pandoc -> report.tex, then 3 xelatex passes (TOC, list of figures/tables need them).
$(BUILD)/report.pdf: $(CH) $(HERE)Makefile $(HERE)template/wrap-code.lua $(HERE)template/header.tex $(HERE)template/cover.tex $(wildcard $(HERE)figures/*.png) | $(BUILD)
	cd $(HERE)chapters && pandoc $(PANDOC_COMMON) $(notdir $(CH)) -s -o $(BUILD)/report.tex \
	  --top-level-division=chapter --number-sections \
	  -V documentclass=scrbook -V classoption=oneside -V fontsize=13pt \
	  -V papersize=a4 -V geometry:left=3cm,right=2cm,top=2.5cm,bottom=2.5cm \
	  --syntax-highlighting=none --lua-filter=$(HERE)template/wrap-code.lua \
	  -H $(HERE)template/header.tex -B $(HERE)template/cover.tex
	cd $(HERE)chapters && for i in 1 2 3; do \
	  xelatex -interaction=nonstopmode -halt-on-error -output-directory=$(BUILD) $(BUILD)/report.tex >$(BUILD)/xelatex.log 2>&1 \
	  || { grep -A8 '^!' $(BUILD)/xelatex.log; exit 1; }; done

# Secondary output; raw LaTeX (cover, TOC) is ignored, Word builds its own TOC.
$(BUILD)/report.docx: $(CH) | $(BUILD)
	cd $(HERE)chapters && pandoc $(PANDOC_COMMON) $(notdir $(CH)) -o $@ --toc --number-sections --top-level-division=chapter \
	  --metadata title="Hệ thống giám sát sức khỏe an toàn" --metadata author="Nguyễn Hữu Thông"

$(BUILD):
	mkdir -p $@

clean:
	rm -rf $(BUILD)/*
