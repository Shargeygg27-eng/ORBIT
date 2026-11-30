// Experimental native adapter. Not part of release IPA.
// This source is intended for compatibility tests with pinned upstream engines.
package orbitextra

import (
    "context"
    stdjson "encoding/json"
    "errors"
    "fmt"
    "net"
    "os"
    "path/filepath"
    "sync"
    "time"

    box "github.com/sagernet/sing-box"
    "github.com/sagernet/sing-box/include"
    "github.com/sagernet/sing-box/option"
    singjson "github.com/sagernet/sing/common/json"
    "github.com/metacubex/mihomo/hub/executor"
    C "github.com/metacubex/mihomo/constant"
    "github.com/metacubex/mihomo/listener"
)

var (
    mu sync.Mutex
    sing *box.Box
    singCancel context.CancelFunc
    mihomoRunning bool
)

func localPort(port int) error {
    if port < 1024 || port > 65535 { return errors.New("invalid loopback port") }
    return nil
}

// StartSingBox uses real upstream lifecycle, with an explicit local SOCKS
// listener. The caller must provide a reviewed native outbound JSON object.
func StartSingBox(port int, outboundJSON string) error {
    mu.Lock()
    defer mu.Unlock()
    if err := localPort(port); err != nil { return err }
    if sing != nil || mihomoRunning { return errors.New("engine busy") }
    var out map[string]any
    if err := stdjson.Unmarshal([]byte(outboundJSON), &out); err != nil { return errors.New("invalid outbound") }
    switch out["type"] {
    case "direct", "vless", "vmess", "trojan", "shadowsocks", "socks", "hysteria2":
    default: return errors.New("unsupported outbound")
    }
    out["tag"] = "orbit-proxy"
    conf := map[string]any{
        "log": map[string]any{"disabled": true},
        "inbounds": []any{map[string]any{"type":"socks","tag":"orbit-in","listen":"127.0.0.1","listen_port":port}},
        "outbounds": []any{out},
        "route": map[string]any{"final":"orbit-proxy"},
    }
    data, err := stdjson.Marshal(conf)
    if err != nil { return errors.New("invalid configuration") }
    ctx, cancel := context.WithCancel(include.Context(context.Background()))
    opts, err := singjson.UnmarshalExtendedContext[option.Options](ctx,data)
    if err != nil { cancel(); return errors.New("sing-box configuration rejected") }
    instance, err := box.New(box.Options{Options:opts,Context:ctx})
    if err != nil { cancel(); return errors.New("sing-box construction failed") }
    if err = instance.Start(); err != nil { _=instance.Close(); cancel(); return errors.New("sing-box start failed") }
    if err = checkListener(port); err != nil { _=instance.Close(); cancel(); return err }
    sing, singCancel = instance,cancel
    return nil
}
func StopSingBox() error {
    mu.Lock(); defer mu.Unlock()
    if sing == nil { return nil }
    err := sing.Close()
    singCancel()
    sing, singCancel = nil,nil
    if err != nil { return errors.New("sing-box stop failed") }
    return nil
}

// StartMihomo wraps the real executor rather than launching a subprocess.
// No OS TUN, controller, remote providers, or system proxy are configured.
func StartMihomo(port int, home string, outboundJSON string) error {
    mu.Lock(); defer mu.Unlock()
    if err := localPort(port); err != nil { return err }
    if sing != nil || mihomoRunning { return errors.New("engine busy") }
    if !filepath.IsAbs(home) { return errors.New("invalid home directory") }
    if err := os.MkdirAll(home,0700); err != nil { return errors.New("cannot create home") }
    var out map[string]any
    if err := stdjson.Unmarshal([]byte(outboundJSON), &out); err != nil { return errors.New("invalid outbound") }
    direct := out["type"] == "direct"
    switch out["type"] {
    case "direct", "vless", "vmess", "trojan", "ss", "socks5", "hysteria2":
    default: return errors.New("unsupported outbound")
    }
    conf := map[string]any{
        "socks-port":port,"allow-lan":false,"bind-address":"127.0.0.1","mode":"rule","log-level":"silent",
        "ipv6":true,"find-process-mode":"off","geo-auto-update":false,
        "dns":map[string]any{"enable":false},"tun":map[string]any{"enable":false},
        "rules":[]string{"MATCH,DIRECT"},
    }
    if !direct {
        out["name"]="orbit-proxy"
        conf["proxies"]=[]any{out}
        conf["rules"]=[]string{"MATCH,orbit-proxy"}
    }
    data, err := stdjson.Marshal(conf)
    if err != nil { return errors.New("invalid configuration") }
    C.SetHomeDir(home)
    C.SetConfig(filepath.Join(home,"config.yaml"))
    cfg, err := executor.ParseWithBytes(data)
    if err != nil { return errors.New("mihomo configuration rejected") }
    executor.ApplyConfig(cfg,true)
    if listener.GetPorts().SocksPort != port { executor.Shutdown(); return errors.New("mihomo listener failed") }
    if err := checkListener(port); err != nil { executor.Shutdown(); return err }
    mihomoRunning = true
    return nil
}
func StopMihomo() {
    mu.Lock(); defer mu.Unlock()
    if mihomoRunning { executor.Shutdown(); mihomoRunning=false }
}
func checkListener(port int) error {
    c,err:=net.DialTimeout("tcp",fmt.Sprintf("127.0.0.1:%d",port),2*time.Second)
    if err != nil { return errors.New("loopback listener unavailable") }
    return c.Close()
}

// Used by the extension watchdog; listener reachability is not a remote probe.
func ListenerRunning(port int) bool { return checkListener(port) == nil }
