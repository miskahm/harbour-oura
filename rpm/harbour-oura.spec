Name:       harbour-oura
Summary:    Private Oura Ring dashboard for Sailfish OS
Version:    0.18.0
Release:    1
Requires:   qml(Nemo.KeepAlive)
# D-Bus library under AFL 2.1, see DBUS-COPYING.
License:    MIT AND AFL
URL:        https://github.com/miskahm/harbour-oura
Source0:    %{name}-%{version}.tar.bz2

BuildRequires:  cmake
BuildRequires:  gcc-c++
BuildRequires:  pkgconfig(sailfishapp)
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Network)
BuildRequires:  pkgconfig(Qt5DBus)

# build-helper.sh supplies the Rust static archive for the target.

%description
Native SailfishOS app that reads an Oura Ring directly over Bluetooth LE
and shows a local health dashboard: sleep stages and scores, HRV, resting
heart rate, skin temperature deviation, daily activity and hourly heart
rate history. No Oura cloud account, no telemetry, no network calls beyond
the local OS Bluetooth stack. Data stays on the device. Includes a demo
mode with bundled sample data.

%prep
%setup -q -n %{name}-%{version}

%build
%cmake .
make %{?_smp_mflags}

%install
rm -rf %{buildroot}
%cmake_install
%{__strip} --strip-unneeded %{buildroot}%{_bindir}/%{name}

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}/qml
%{_datadir}/icons/hicolor/86x86/apps/%{name}.png
%{_datadir}/icons/hicolor/108x108/apps/%{name}.png
%{_datadir}/icons/hicolor/128x128/apps/%{name}.png
%{_datadir}/icons/hicolor/172x172/apps/%{name}.png
%{_datadir}/applications/%{name}.desktop
%{_datadir}/harbour-oura/DBUS-COPYING

%changelog
* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.18.0-1
- Add optional local gait-based steps with movement intensity fallback and source labels.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.17.1-1
- Check short bedtime markers before merging or extending them into sleep windows.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.17.0-1
- Show movement freshness and unrounded step estimates, align hourly pulse and isolate workout energy by ring.
- Speed up clock lookups, Routes matching and activity reviews.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.16.0-1
- Match shared Routes workouts with ring movement, coverage and estimated cadence.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.15.0-1
- Improve movement detection, correct cycling and swimming steps and estimate workout energy.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.14.0-1
- Show weekly cumulative stress and explain daily Resilience with contributor bars.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.13.0-1
- Add weekly training load, personal comparisons and grouped stress and recovery periods.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.12.0-1
- Show quiet waking pulse ranges, fit weekly changes and exclude sedentary calories.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.11.0-1
- Add local daytime stress estimates, calibration history and resilience trends.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.10.0-1
- Add workout HR recordings, zone time, coverage and activity labels.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.9.0-1
- Add experimental local Readiness with contributor history and movement suggestions.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.8.1-1
- Add optional profile reuse, nightly oxygen selection and overnight heart rate timing.
- Reduce summary processing and identify additional recording events.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.8.0-2
- Add local heart profile, optical recording progress and experimental cardiovascular age.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.7.2-1
- Keep paired cover actions in place and show sync progress and results.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.7.1-1
- Keep both cover arrows and show live heart rate progress and results.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.7.0-1
- Configure and verify native ring features. Reduce history and Bluetooth overhead.
* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.6.6-1
- Add cover measurements, Routes workout monitoring and capture diagnostics.
* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.6.5-1
- Sync automatically on launch, resume and hourly while running.
- Show last ring charge, time asleep and live heart rate relative to maximum on the cover.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.6.4-1
- Keep sync diagnostics out of JSON and show the paired state before the first sync.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.6.3-1
- Establish Bluetooth pairing before app setup and reconnect by verified device path.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.6.2-1
- Always remove the verified Bluetooth bond when forgetting a ring and return to setup.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.6.1-1
- Guide initial pairing, filter cached scan results and optionally forget the system bond.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.6.0-1
- Add a dashboard menu, selectable trends, private tags, Rest Mode and activity preferences.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.5.1-1
- Add swipe navigation, dated vitals, sleep timing and a Today heart rate chart.

* Sat Jan 02 2027 harbour-oura contributors <noreply@example.org> - 0.5.0-1
- Add Today, Vitals and My Health views, trend comparisons and baseline progress.

* Wed Dec 30 2026 harbour-oura contributors <noreply@example.org> - 0.4.0-1
- Add a configurable daily step goal and progress rings on Overview, Activity History and the cover.

* Wed Dec 30 2026 harbour-oura contributors <noreply@example.org> - 0.3.1-1
- Link the Rust backend and D-Bus client into the main executable.

* Wed Dec 30 2026 harbour-oura contributors <noreply@example.org> - 0.3.0-1
- Exchange local daily summaries with Routes.

* Sun Dec 27 2026 harbour-oura contributors <noreply@example.org> - 0.2.0-1
- Compact page titles and interactive cover with automatic and manual navigation.

* Thu Dec 24 2026 harbour-oura contributors <noreply@example.org> - 0.1.0-1
- Initial Sailfish OS release: cloud-free Oura BLE sync (open_oura helper),
  local dashboard (open_health summary), demo mode.
