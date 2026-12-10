# Build Guide for Mac OS/X

Fractorium builds natively for Apple Silicon (arm64). GPU rendering uses Apple's OpenCL 1.2 driver.

Install Xcode from the App Store

Install Command Line Tools for Xcode

Install [homebrew](http://brew.sh/).

Clone the repository:

```
git clone https://github.com/mfeemster/fractorium.git
```

Install Qt and the dependencies:

```
brew install qt glm jpeg-turbo libpng libxml2 openexr imath
```

Homebrew installs `qmake` into `/opt/homebrew/bin`, which is already on `PATH` after the Homebrew setup.

Building:

```
cd fractorium
qmake CONFIG+=release
make
```
Or open main.pro in Qt Creator, select release and build all.

Creating the app bundle:

```
cd dist/scripts
QT_DIR=/opt/homebrew ./build_mac.sh
```

Running the binary from the release folder:

```
cd ..
cd Bin/release
./fractorium
```

Installing:

```
Open Fractorium.dmg and copy Fractorium.app to /Applications.
```

## GPU rendering

Apple GPUs do not support double precision in OpenCL. When OpenCL rendering is selected on such a device, Fractorium, EmberRender, EmberAnimate and EmberGenome render in single precision.
