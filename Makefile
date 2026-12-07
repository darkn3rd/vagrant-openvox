NAME := vagrant-openvox
VERSION := $(shell sed -n 's/.*VERSION = "\(.*\)".*/\1/p' lib/vagrant-openvox/version.rb)
TAG := v$(VERSION)
GEM := pkg/$(NAME)-$(VERSION).gem
SOURCES := $(NAME).gemspec README.md CHANGELOG.md LICENSE $(shell find lib locales -type f)
SCRIPTS := lib/vagrant-openvox/scripts/install_openvox.sh scripts/doctor.sh test/installer/run.sh \
	test/integration/run.sh

# Examples brought up by test-integration, on real VMs.
EXAMPLES ?= apply agent

# The specs need Vagrant's library, so they run on Vagrant's own Ruby with
# rspec installed into .gems/.
VAGRANT_RUBY := /opt/vagrant/embedded/bin/ruby
VAGRANT_GEM := /opt/vagrant/embedded/bin/gem
GEMS := $(CURDIR)/.gems
GEM_ENV := GEM_HOME=$(GEMS) GEM_PATH=$(GEMS):/opt/vagrant/embedded/gems
RSPEC := $(GEMS)/bin/rspec

.PHONY: test test-unit test-installer test-integration lint build install uninstall clean \
	check-release publish tag github-release release

test: test-unit test-installer

test-unit: $(RSPEC)
	$(GEM_ENV) $(VAGRANT_RUBY) $(RSPEC) spec

test-installer:
	sh test/installer/run.sh

# Takes several minutes and needs a provider; not part of test or release.
test-integration:
	sh test/integration/run.sh $(EXAMPLES)

$(RSPEC):
	$(GEM_ENV) $(VAGRANT_GEM) install rspec --no-document

lint:
	shellcheck $(SCRIPTS)

build: $(GEM)

$(GEM): $(SOURCES)
	mkdir -p pkg
	gem build $(NAME).gemspec --output $@

install: $(GEM)
	vagrant plugin install $(GEM)

uninstall:
	vagrant plugin uninstall $(NAME)

clean:
	rm -rf pkg .gems

# A release must come from a clean, pushed tree, and its version must
# not be on RubyGems or tagged yet: a pushed gem version can't be
# replaced, only yanked.
check-release:
	@test -n "$(VERSION)" || { echo "no VERSION in lib/vagrant-openvox/version.rb"; exit 1; }
	@test -z "$$(git status --porcelain)" || { echo "uncommitted or untracked files; commit them first"; exit 1; }
	@git fetch --quiet origin
	@test -z "$$(git log --oneline @{upstream}..HEAD 2>/dev/null)" || \
		{ echo "unpushed commits; push them first"; exit 1; }
	@! git rev-parse --quiet --verify "refs/tags/$(TAG)" >/dev/null || \
		{ echo "tag $(TAG) already exists; bump the version"; exit 1; }
	@code=$$(curl -s -o /dev/null -w '%{http_code}' \
		https://rubygems.org/api/v2/rubygems/$(NAME)/versions/$(VERSION).json); \
		test "$$code" = 404 || { echo "$(NAME) $(VERSION) is already on RubyGems; bump the version"; exit 1; }
	@echo "$(NAME) $(VERSION) can be released from $$(git branch --show-current) at $$(git rev-parse --short HEAD)"

# gem push asks for an MFA code from your authenticator app
publish: $(GEM)
	gem push $(GEM)

tag:
	git tag -a $(TAG) -m "$(NAME) $(VERSION)"
	git push origin $(TAG)

github-release: $(GEM)
	gh release create $(TAG) $(GEM) --title $(TAG) --generate-notes --verify-tag

release: check-release lint test
	$(MAKE) publish
	$(MAKE) tag
	$(MAKE) github-release
