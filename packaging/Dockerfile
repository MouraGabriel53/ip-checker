# As gems com código C só servem para a versão do Ruby em que foram compiladas.
# O pacote leva as duas; o Bundler escolhe pela pasta vendor/bundle/ruby/<versão>.
FROM ubuntu:24.04 AS gems-24.04
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends ruby-dev ruby-bundler build-essential libyaml-dev libssl-dev pkg-config ca-certificates >/dev/null
WORKDIR /opt/ip-checker
COPY Gemfile Gemfile.lock ./
COPY packaging/bundle-config .bundle/config
RUN bundle install --quiet --jobs 4

FROM ubuntu:26.04 AS gems-26.04
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends ruby-dev ruby-bundler build-essential libyaml-dev libssl-dev pkg-config ca-certificates >/dev/null
WORKDIR /opt/ip-checker
COPY Gemfile Gemfile.lock ./
COPY packaging/bundle-config .bundle/config
RUN bundle install --quiet --jobs 4

FROM gems-24.04 AS package
RUN apt-get install -y -qq tzdata >/dev/null
ARG VERSION
COPY . .
COPY --from=gems-26.04 /opt/ip-checker/vendor/bundle vendor/bundle
RUN set -eu; \
    RAILS_ENV=production SECRET_KEY_BASE_DUMMY=1 bundle exec rake assets:precompile; \
    root=/pkg; app=$root/opt/ip-checker; \
    mkdir -p $app $root/usr/lib/systemd/system $root/usr/share/applications $root/usr/share/icons/hicolor/scalable/apps; \
    rm -rf vendor/bundle/ruby/*/cache tmp/* log/*; \
    find vendor/bundle -name '*.o' -delete; \
    cp -a .bundle Gemfile Gemfile.lock Rakefile config.ru app bin config db deploy lib log public tmp vendor $app/; \
    mv $app/deploy/*.service $app/deploy/*.timer $app/deploy/*.path $root/usr/lib/systemd/system/; \
    install -D -m 755 deploy/ip-checker $root/usr/bin/ip-checker; \
    rm $app/deploy/ip-checker; \
    cp packaging/ip-checker.desktop $root/usr/share/applications/; \
    cp public/icon.svg $root/usr/share/icons/hicolor/scalable/apps/ip-checker.svg; \
    cp -r packaging/debian $root/DEBIAN; \
    chmod 755 $root/DEBIAN/preinst $root/DEBIAN/postinst $root/DEBIAN/prerm $root/DEBIAN/postrm; \
    chmod -R u=rwX,go=rX $app; \
    { echo "Version: $VERSION"; echo "Installed-Size: $(du -sk --exclude=DEBIAN $root | cut -f1)"; } >> $root/DEBIAN/control; \
    mkdir /out; dpkg-deb --root-owner-group --build $root /out/ip-checker_${VERSION}_amd64.deb

FROM scratch
COPY --from=package /out/ /
