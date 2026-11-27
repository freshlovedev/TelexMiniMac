using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Automation;

namespace TelexMini
{
    // Foreground notifications only: no keyboard/mouse hook and no UI Automation.
    internal sealed class GameGuard : IDisposable
    {
        delegate void WinEventProc(IntPtr hook,uint evt,IntPtr window,int obj,int child,uint thread,uint time);
        [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min,uint max,IntPtr module,WinEventProc callback,uint process,uint thread,uint flags);
        [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr hook);
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out uint process);
        readonly WinEventProc callback;
        readonly Action<bool> changed;
        IntPtr hook, lastWindow;
        uint lastProcess;
        bool game;
        internal GameGuard(Action<bool> onChanged) {
            changed=onChanged; callback=delegate { Check(); };
            hook=SetWinEventHook(3,3,IntPtr.Zero,callback,0,0,0); // EVENT_SYSTEM_FOREGROUND
            Check();
        }
        internal void RefreshPolicy() {lastWindow=IntPtr.Zero;lastProcess=0;Check();}
        internal void Check() {
            IntPtr window=Native.GetForegroundWindow();
            if(window==lastWindow) return;
            lastWindow=window;
            uint pid; GetWindowThreadProcessId(window,out pid);
            if(pid==lastProcess) return;
            lastProcess=pid;
            bool next=false;
            try { using(var process=Process.GetProcessById((int)pid)) next=ContextPolicy.ShouldYieldKeys(process.ProcessName); }
            catch(ArgumentException) { } catch(InvalidOperationException) { } catch(System.ComponentModel.Win32Exception) { }
            if(next!=game) { game=next; changed(game); }
        }
        public void Dispose() { if(hook!=IntPtr.Zero) { UnhookWinEvent(hook); hook=IntPtr.Zero; } }
    }
    internal enum InputContextKind { Text, Terminal, Password, Checking, Unavailable }
    internal static class ContextPolicy
    {
        internal static bool IsSteamRemote(string name) {
            name=(name ?? "").ToLowerInvariant();
            if(name.EndsWith(".exe")) name=name.Substring(0,name.Length-4);
            return name=="streaming_client";
        }
        internal static bool ShouldYieldKeys(string name) {
            return IsGame(name) || IsRemoteClient(name) || IsUserExcluded(name);
        }
        internal static bool IsRemoteClient(string name) {
            name=(name ?? "").Trim().ToLowerInvariant();
            if(name.EndsWith(".exe"))name=name.Substring(0,name.Length-4);
            // Real keyboard forwarding clients only. Do not apply to browsers,
            // IDEs, normal Windows UI or background remote *servers*.
            switch(name) {
                case "streaming_client": case "mstsc": case "msrdc":
                case "rdclient": case "anydesk": case "teamviewer":
                case "rustdesk": case "parsec": case "vncviewer":
                case "vncviewer64": case "moonlight": return true;
                default: return false;
            }
        }
        internal static bool IsUserExcluded(string name) {
            name=(name ?? "").Trim().ToLowerInvariant();
            if(name.EndsWith(".exe")) name=name.Substring(0,name.Length-4);
            if(name.Length==0) return false;
            return MatchesExcluded(name,UserPreferences.String("ExcludedApps",""));
        }
        internal static bool MatchesExcluded(string name,string list) {
            name=(name ?? "").Trim().ToLowerInvariant();
            if(name.EndsWith(".exe")) name=name.Substring(0,name.Length-4);
            foreach(string entry in (list ?? "").Split(new[]{','},StringSplitOptions.RemoveEmptyEntries)) {
                string item=entry.Trim().ToLowerInvariant();
                if(item.EndsWith(".exe")) item=item.Substring(0,item.Length-4);
                if(item==name) return true;
            }
            return false;
        }
        internal static bool IsGame(string name) {
            name=(name ?? "").ToLowerInvariant();
            if(name.EndsWith(".exe")) name=name.Substring(0,name.Length-4);
            return name.StartsWith("fightcade") || name.StartsWith("fcade") ||
                name=="fbneo" || name.StartsWith("fbneo_") || name=="fba" || name=="fba64" ||
                name=="flycast" || name=="flycast-dojo";
        }
        internal static bool IsTerminal(string name) {
            name=(name ?? "").ToLowerInvariant();
            if(name.EndsWith(".exe")) name=name.Substring(0,name.Length-4);
            switch(name) {
                case "windowsterminal": case "windowsterminalpreview": case "cmd":
                case "powershell": case "pwsh": case "conhost": case "openconsole":
                case "wsl": case "bash": case "mintty": case "putty": case "kitty":
                case "wezterm-gui": case "alacritty": case "hyper": return true;
                default: return false;
            }
        }
        internal static bool UseVietnamese(bool preferred, bool automatic, InputContextKind context) {
            if (!preferred) return false;
            // Fail closed while password classification is pending or unavailable.
            // Password protection is independent of optional terminal detection.
            if (context==InputContextKind.Password ||
                context==InputContextKind.Checking || context==InputContextKind.Unavailable) return false;
            return !automatic || context==InputContextKind.Text;
        }
    }
    // UIA runs only on this background MTA worker, never inside the keyboard hook.
    // Only focus metadata is queried. ValuePattern/TextPattern and field contents are never read.
    internal sealed class InputContextMonitor : IDisposable
    {
        internal sealed class Snapshot {
            internal readonly IntPtr Window, Focus;
            internal readonly InputContextKind Kind;
            internal readonly uint ProcessId;
            internal readonly int Revision, Tick;
            // UIA identity distinguishes web fields sharing a native HWND.
            internal readonly int[] FocusRuntimeId;
            internal Snapshot(IntPtr window, IntPtr focus, uint processId, InputContextKind kind,
                              int revision, int[] focusRuntimeId=null) {
                Window=window; Focus=focus; ProcessId=processId;
                Kind=kind; Revision=revision; Tick=Environment.TickCount;
                FocusRuntimeId=focusRuntimeId;
            }
        }
        readonly AutoResetEvent wake=new AutoResetEvent(false);
        readonly Thread worker;
        volatile bool stopped;
        volatile bool enabled;
        volatile Snapshot current=new Snapshot(IntPtr.Zero,IntPtr.Zero,0,InputContextKind.Checking,0);
        int revision;
        int requestPending;
        int accessibilityQueries;
        internal int AccessibilityQueries { get { return Volatile.Read(ref accessibilityQueries); } }
        uint lastProcess;
        string processName="";
        readonly AutomationFocusChangedEventHandler focusHandler;
        internal InputContextMonitor() {
            // Ignore repeated focus events for the identical verified element.
            // A changed or unknown element/password property is reclassified.
            focusHandler=delegate(object sender,AutomationFocusChangedEventArgs args) {
                if(!IsDuplicateFocusNotification(sender as AutomationElement))
                    RequestCheck();
            };
            worker=new Thread(Run) { IsBackground=true, Name="Telex Mini focus metadata" };
            worker.SetApartmentState(ApartmentState.MTA); worker.Start();
        }
        internal Snapshot Current { get { return current; } }
        internal bool Enabled {
            get { return enabled; }
            // Keep the monitor alive in manual English mode. A V/E toggle then
            // reuses the exact focused-control classification without waiting for UIA.
            // Disabling only for a game/remote pause invalidates the old snapshot.
            set {
                if(enabled==value) return;
                enabled=value;
                Interlocked.Increment(ref revision);
                wake.Set();
            }
        }
        internal void RequestCheck() {
            if(stopped || !enabled) return;
            // UIAutomation and WinEvent can both report the same focus transition
            // many times per second. Keep a single outstanding classification
            // instead of invalidating it and allocating COM objects for each event.
            if(Interlocked.Exchange(ref requestPending,1)==0) {
                Interlocked.Increment(ref revision);
                wake.Set();
            }
        }
        internal static bool SameStableFocus(Snapshot a,Snapshot b) {
            if(a==null || b==null || a.Kind!=b.Kind ||
               !SnapshotMatches(a,b.Window,b.Focus,b.ProcessId) ||
               a.FocusRuntimeId==null || b.FocusRuntimeId==null ||
               a.FocusRuntimeId.Length!=b.FocusRuntimeId.Length)return false;
            for(int i=0;i<a.FocusRuntimeId.Length;i++)
                if(a.FocusRuntimeId[i]!=b.FocusRuntimeId[i])return false;
            return true;
        }
        bool IsDuplicateFocusNotification(AutomationElement element) {
            if(element==null || !enabled || stopped)return false;
            Snapshot snapshot=current;
            if(snapshot==null || snapshot.FocusRuntimeId==null ||
               (snapshot.Kind!=InputContextKind.Text && snapshot.Kind!=InputContextKind.Password) ||
               snapshot.Revision!=Volatile.Read(ref revision) ||
               snapshot.Window!=Native.GetForegroundWindow() ||
               snapshot.Focus!=FocusOf(snapshot.Window))return false;
            try {
                int[] runtimeId=element.GetRuntimeId();
                if(runtimeId==null || runtimeId.Length!=snapshot.FocusRuntimeId.Length)return false;
                for(int i=0;i<runtimeId.Length;i++)
                    if(runtimeId[i]!=snapshot.FocusRuntimeId[i])return false;
                // A password-property change always triggers reclassification.
                object password=element.GetCurrentPropertyValue(AutomationElement.IsPasswordProperty,true);
                return password is bool &&
                       ((bool)password)==(snapshot.Kind==InputContextKind.Password);
            } catch(ElementNotAvailableException) {} catch(InvalidOperationException) {}
              catch(COMException) {} catch(UnauthorizedAccessException) {}
            return false;
        }
        internal static bool SnapshotMatches(Snapshot snapshot,IntPtr window,IntPtr focus,uint processId) {
            return snapshot!=null && snapshot.Window==window &&
                snapshot.Focus==focus && snapshot.ProcessId==processId;
        }
        internal static bool IsVerifiedClassification(Snapshot snapshot,IntPtr window,
                                                     IntPtr focus,uint processId,int currentRevision) {
            if(!SnapshotMatches(snapshot,window,focus,processId,currentRevision))return false;
            if(snapshot.Kind==InputContextKind.Terminal)return true;
            // No shortcut when the web/UIA element cannot be identified:
            // password detection remains fail-closed.
            return (snapshot.Kind==InputContextKind.Text ||
                    snapshot.Kind==InputContextKind.Password) &&
                   snapshot.FocusRuntimeId!=null;
        }
        internal bool HasVerifiedClassification(IntPtr window,IntPtr focus,uint processId) {
            return IsVerifiedClassification(current,window,focus,processId,
                Volatile.Read(ref revision));
        }
        internal static bool SnapshotMatches(Snapshot snapshot,IntPtr window,IntPtr focus,
                                             uint processId,int currentRevision) {
            return SnapshotMatches(snapshot,window,focus,processId) &&
                snapshot.Revision==currentRevision;
        }
        internal InputContextKind GetKind(IntPtr window,IntPtr focus) {
            uint processId=0;
            GetWindowThreadProcessId(window,out processId);
            return GetKind(window,focus,processId);
        }
        internal InputContextKind GetKind(IntPtr window,IntPtr focus,uint processId) {
            if(window==IntPtr.Zero || focus==IntPtr.Zero || processId==0)
                return InputContextKind.Checking;
            if(IsNativePassword(focus)) return InputContextKind.Password;
            if(IsStandardNativeEdit(focus)) return InputContextKind.Text;
            Snapshot snapshot=current;
            // Reuse metadata for the same exact control and process. A changed
            // control must be reclassified asynchronously before typing.
            return SnapshotMatches(snapshot,window,focus,processId,Volatile.Read(ref revision))
                ? snapshot.Kind : InputContextKind.Checking;
        }
        internal static IntPtr FocusOf(IntPtr window) {
            if(window==IntPtr.Zero) return IntPtr.Zero;
            var info=new Native.GUIInfo { Size=Marshal.SizeOf(typeof(Native.GUIInfo)) };
            Native.GetGUIThreadInfo(Native.GetWindowThreadProcessId(window,IntPtr.Zero),ref info);
            return info.Focus;
        }
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window,out uint process);
        [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern int GetClassName(IntPtr window,StringBuilder name,int count);
        [DllImport("user32.dll",EntryPoint="GetWindowLongW")] static extern int GetWindowLong(IntPtr window,int index);
        internal static bool IsStandardNativeEdit(IntPtr focus) {
            if(focus==IntPtr.Zero) return false;
            var name=new StringBuilder(128); GetClassName(focus,name,name.Capacity);
            string value=name.ToString();
            // Only genuine Win32/WinForms edit controls, not browser or custom HWNDs.
            return value.Equals("Edit",StringComparison.OrdinalIgnoreCase) ||
                   value.StartsWith("WindowsForms10.EDIT.",StringComparison.OrdinalIgnoreCase);
        }
        internal static bool IsNativePassword(IntPtr focus) {
            if(focus==IntPtr.Zero) return false;
            var name=new StringBuilder(128); GetClassName(focus,name,name.Capacity);
            string value=name.ToString();
            return (value.Equals("Edit",StringComparison.OrdinalIgnoreCase) || value.IndexOf("EDIT",StringComparison.OrdinalIgnoreCase)>=0)
                && (GetWindowLong(focus,-16)&0x20)!=0;
        }
        void Refresh() {
            if(!enabled || stopped) return;
            int version=Volatile.Read(ref revision);
            IntPtr window=Native.GetForegroundWindow(), focus=FocusOf(window);
            uint pid=0; GetWindowThreadProcessId(window,out pid);
            Snapshot cached=current;
            // Avoid re-querying UI Automation every 750 ms for an unchanged field.
            if(SnapshotMatches(cached,window,focus,pid,version) && (cached.Kind!=InputContextKind.Unavailable || unchecked(Environment.TickCount-cached.Tick)<1000)) return;
            InputContextKind kind=InputContextKind.Unavailable;
            int[] focusRuntimeId=null;
            try {
                if(pid!=lastProcess) {
                    using(var process=Process.GetProcessById((int)pid)) processName=process.ProcessName;
                    lastProcess=pid;
                }
                if(IsNativePassword(focus)) kind=InputContextKind.Password;
                else if(IsStandardNativeEdit(focus)) kind=InputContextKind.Text;
                else if(ContextPolicy.ShouldYieldKeys(processName) || ContextPolicy.IsTerminal(processName)) kind=InputContextKind.Terminal;
                else {
                    if(!enabled || stopped) return;
                    Interlocked.Increment(ref accessibilityQueries);
                    AutomationElement element=AutomationElement.FocusedElement;
                    if(element!=null) {
                        object password=element.GetCurrentPropertyValue(AutomationElement.IsPasswordProperty,true);
                        if(password is bool) {
                            kind=(bool)password ? InputContextKind.Password : InputContextKind.Text;
                            focusRuntimeId=element.GetRuntimeId();
                        }
                    }
                }
            } catch(ElementNotAvailableException) { }
              catch(InvalidOperationException) { }
              catch(System.ComponentModel.Win32Exception) { }
              catch(ArgumentException) { }
              catch(COMException) { }
              catch(UnauthorizedAccessException) { }
            if(enabled && !stopped && version==Volatile.Read(ref revision) && window==Native.GetForegroundWindow() && focus==FocusOf(window))
                current=new Snapshot(window,focus,pid,kind,version,focusRuntimeId);
        }
        void Run() {
            bool subscribed=false;
            try {
                while(!stopped) {
                    if(!enabled) {
                        if(subscribed) {
                            try { Automation.RemoveAutomationFocusChangedEventHandler(focusHandler); }
                            catch(COMException) { } catch(InvalidOperationException) { }
                            subscribed=false;
                        }
                        // No polling and no accessibility subscription while disabled.
                        if(!enabled && !stopped) wake.WaitOne();
                        continue;
                    }
                    if(!subscribed) {
                        try { Automation.AddAutomationFocusChangedEventHandler(focusHandler); subscribed=true; }
                        catch(COMException) { } catch(InvalidOperationException) { }
                    }
                    // Foreground/UIA events wake immediately; less idle polling.
                    // The longer fallback still catches providers that lose events.
                    // Clear the pending flag BEFORE querying UIA. A new focus
                    // event during the query must increment revision and wake
                    // the worker again, otherwise a browser password-field
                    // transition inside one HWND could be missed.
                    Interlocked.Exchange(ref requestPending,0);
                    Refresh();
                    wake.WaitOne(500);
                }
            } finally {
                if(subscribed) {
                    try { Automation.RemoveAutomationFocusChangedEventHandler(focusHandler); }
                    catch(COMException) { } catch(InvalidOperationException) { }
                }
                // A provider may be slow; process shutdown never waits indefinitely for it.
            }
        }
        public void Dispose() { stopped=true; wake.Set(); if(worker.Join(150)) wake.Dispose(); }
    }
}
