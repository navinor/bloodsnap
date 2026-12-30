# GNOME on Wayland without a monitor, with the package from dist installed. Build it from the root of the repository.
ARG IMAGE
FROM $IMAGE
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq -o Acquire::Languages=none && apt-get install -y -qq --no-install-recommends \
    gnome-shell gnome-control-center gnome-settings-daemon nautilus xwayland adwaita-icon-theme gsettings-desktop-schemas dconf-gsettings-backend \
    xdg-desktop-portal xdg-desktop-portal-gnome xdg-desktop-portal-gtk pipewire wireplumber pipewire-pulse dbus dbus-user-session \
    python3-dbus imagemagick x11-utils xdotool wl-clipboard procps libglib2.0-bin libgl1-mesa-dri fonts-dejavu-core fonts-noto-core >/dev/null
# GNOME looks for systemd's login service if the folder is there.
RUN useradd -m me && rm -df /run/systemd/seats && mkdir -p /run/dbus /tmp/.X11-unix && chmod 1777 /tmp/.X11-unix \
    && convert -size 1280x800 -seed 7 plasma:tomato-steelblue /usr/local/share/bloodsnap-wall.png
COPY dist/*.deb /tmp/
# The layers above can come from a cache whose package list is out of date.
RUN apt-get update -qq -o Acquire::Languages=none && apt-get install -y -qq --no-install-recommends /tmp/bloodsnap_*.deb >/dev/null
