# Maintainer: Local Build

pkgname=sensindicator
pkgver=0.3.14
pkgrel=1
pkgdesc='Small GTK3 tray sensor monitor with SNI support'
arch=('x86_64')
url='https://local/sensindicator'
license=('custom:unknown')
depends=('gtk3' 'lm_sensors')
makedepends=('meson' 'ninja' 'vala' 'pkgconf')
source=()
sha256sums=()

build() {
  cd "$startdir"
  meson setup build-pkg --prefix=/usr --buildtype=release --wrap-mode=nodownload
  meson compile -C build-pkg
}

package() {
  cd "$startdir"
  DESTDIR="$pkgdir" meson install -C build-pkg

  install -Dm644 README.md "$pkgdir/usr/share/doc/$pkgname/README.md"
}
