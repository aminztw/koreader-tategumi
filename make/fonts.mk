PHONY += install-fonts

CJK_TC_FONT_NAME = NotoSansCJKtc-Regular.otf
CJK_TC_FONT_VERSION = Sans2.004
CJK_TC_FONT_URL = https://raw.githubusercontent.com/notofonts/noto-cjk/$(CJK_TC_FONT_VERSION)/Sans/OTF/TraditionalChinese/$(CJK_TC_FONT_NAME)
CJK_TC_FONT_SHA256 = dce08bd4fd91aa8aa76ed8fea4b694c2dfb8550f67871e326843212ddbeb88b4
CJK_TC_FONT_CACHE = $(abspath $(OUTPUT_DIR))/cache/NotoSansCJKtc-Regular-$(CJK_TC_FONT_VERSION).otf
CJK_TC_FONT_INSTALL_DIR = $(INSTALL_DIR)/koreader/fonts

$(CJK_TC_FONT_CACHE):
	@mkdir -p "$(@D)"
	@tmp="$@.part"; \
	rm -f "$$tmp"; \
	if command -v curl >/dev/null 2>&1; then \
		curl -fL --retry 5 --retry-delay 5 --retry-max-time 120 "$(CJK_TC_FONT_URL)" -o "$$tmp"; \
	else \
		wget -q --tries=5 --waitretry=5 -O "$$tmp" "$(CJK_TC_FONT_URL)"; \
	fi; \
	if command -v sha256sum >/dev/null 2>&1; then \
		echo "$(CJK_TC_FONT_SHA256)  $$tmp" | sha256sum -c -; \
	else \
		echo "$(CJK_TC_FONT_SHA256)  $$tmp" | shasum -a 256 -c -; \
	fi; \
	mv -f "$$tmp" "$@"

install-fonts: $(CJK_TC_FONT_CACHE)
	@set -e; \
	if [ -L "$(CJK_TC_FONT_INSTALL_DIR)" ]; then \
		rm -f "$(CJK_TC_FONT_INSTALL_DIR)"; \
	fi; \
	install -d "$(CJK_TC_FONT_INSTALL_DIR)/noto" "$(CJK_TC_FONT_INSTALL_DIR)/host"; \
	if [ -d "resources/fonts" ]; then \
		for entry in resources/fonts/*; do \
			[ -e "$$entry" ] || continue; \
			base="$${entry##*/}"; \
			[ "$$base" = "noto" ] && continue; \
			$(SYMLINK) "$$entry" "$(CJK_TC_FONT_INSTALL_DIR)/$$base"; \
		done; \
		if [ -d "resources/fonts/noto" ]; then \
			for entry in resources/fonts/noto/*; do \
				[ -e "$$entry" ] || continue; \
				base="$${entry##*/}"; \
				[ "$$base" = "NotoSansCJKsc-Regular.otf" ] && continue; \
				$(SYMLINK) "$$entry" "$(CJK_TC_FONT_INSTALL_DIR)/noto/$$base"; \
			done; \
		fi; \
	fi; \
	rm -f "$(CJK_TC_FONT_INSTALL_DIR)/noto/NotoSansCJKsc-Regular.otf"; \
	$(SYMLINK) "$(CJK_TC_FONT_CACHE)" "$(CJK_TC_FONT_INSTALL_DIR)/noto/$(CJK_TC_FONT_NAME)"
