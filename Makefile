APP_ID   ?= local.FinderNewDocument
EXT_ID   := $(APP_ID).Extension
DEST     ?= $(HOME)/Applications/New Document.app
export APP_ID

.PHONY: build install enable status reset uninstall templates clean

build:
	./scripts/build.sh

install: build
	mkdir -p "$$(dirname "$(DEST)")"
	rm -rf "$(DEST)"
	ditto "build/New Document.app" "$(DEST)"
	pluginkit -a "$(DEST)/Contents/PlugIns/NewDocumentExtension.appex"
	sleep 3   # registration is asynchronous; enabling straight away finds nothing
	$(MAKE) enable
	open "$(DEST)"

enable:
	pluginkit -e use -i $(EXT_ID)
	@$(MAKE) --no-print-directory status

status:
	@pluginkit -m -v -i $(EXT_ID) || echo "Extension not registered"

# Use when the menu stops appearing: re-register the extension and restart Finder.
reset:
	-pluginkit -r "$(DEST)/Contents/PlugIns/NewDocumentExtension.appex"
	pluginkit -a "$(DEST)/Contents/PlugIns/NewDocumentExtension.appex"
	pluginkit -e use -i $(EXT_ID)
	killall Finder

uninstall:
	-pluginkit -e ignore -i $(EXT_ID)
	-pluginkit -r "$(DEST)/Contents/PlugIns/NewDocumentExtension.appex"
	rm -rf "$(DEST)"

# Regenerate the blank Office templates (python-docx/openpyxl/python-pptx in a throwaway venv).
templates:
	python3 -m venv build/venv
	build/venv/bin/pip install -q python-docx openpyxl python-pptx
	build/venv/bin/python scripts/make-office-templates.py

clean:
	rm -rf build
