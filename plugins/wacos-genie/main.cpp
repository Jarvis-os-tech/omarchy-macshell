#include <GLES3/gl3.h>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/Texture.hpp>
#include <hyprland/src/render/gl/GLFramebuffer.hpp>
#include <hyprland/src/render/transformer/Transformer.hpp>
#include <hyprland/src/render/transformer/TransformerList.hpp>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstddef>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <sstream>
#include <string>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>
#include <vector>
#include <wayland-server-core.h>

#include <hyprland/src/Compositor.hpp>

inline HANDLE g_handle = nullptr;

namespace {

constexpr const char* kVertSrc = R"(#version 300 es
precision highp float;
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUV;
uniform vec2 uOutSize;
out vec2 vUV;
void main() {
    vUV = aUV;
    vec2 ndc = (aPos / max(uOutSize, vec2(1.0))) * 2.0 - 1.0;
    gl_Position = vec4(ndc, 0.0, 1.0);
}
)";

// Fast hardware-interpolated macOS Genie fragment shader (port of WacOS genio_gpu.rs).
// All curve warping happens in a 64-row GL_TRIANGLE_STRIP vertex mesh (130 verts total)
// instead of per-pixel binary search loops, giving smooth 60/120 Hz on integrated GPUs.
constexpr const char* kFragSrc = R"(#version 300 es
precision highp float;

in vec2 vUV;
out vec4 fragColor;

uniform sampler2D uTex;
uniform vec2 uWinSize;
uniform float uRadius;
uniform float uAlpha;
uniform float uForceOpaque;

float roundedBoxSDF(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 uv = clamp(vUV, 0.0, 1.0);
    vec2 px = uv * uWinSize;
    vec2 halfSize = uWinSize * 0.5;
    float d = roundedBoxSDF(px - halfSize, halfSize, uRadius);
    float aa = max(fwidth(d), 0.75);
    float inside = 1.0 - smoothstep(-aa, aa, d);

    // Clip anti-aliased edge cleanly against UV bounds to prevent edge smear.
    vec2 edgeX = smoothstep(vec2(0.0), vec2(aa / max(uWinSize.x, 1.0)), vec2(vUV.x, 1.0 - vUV.x));
    vec2 edgeY = smoothstep(vec2(0.0), vec2(aa / max(uWinSize.y, 1.0)), vec2(vUV.y, 1.0 - vUV.y));
    float mask = inside * edgeX.x * edgeX.y * edgeY.x * edgeY.y;
    if (mask <= 0.001) {
        fragColor = vec4(0.0);
        return;
    }

    vec4 col = texture(uTex, uv);
    float a = mix(col.a, 1.0, uForceOpaque) * mask * uAlpha;
    // Output premultiplied alpha so transparent regions never render as black.
    fragColor = vec4(col.rgb * mask * uAlpha, a);
}
)";

constexpr int kMeshRows = 64;
constexpr int kVertexCount = (kMeshRows + 1) * 2;
constexpr double kGenieDurationSec = 0.36;

struct MeshVertex {
    float x, y;
    float u, v;
};

float clamp01(float x) {
    return std::clamp(x, 0.0f, 1.0f);
}

float smoothstepf(float e0, float e1, float x) {
    float t = clamp01((x - e0) / (e1 - e0));
    return t * t * (3.0f - 2.0f * t);
}

float cubicBezier(float t, float x1, float y1, float x2, float y2) {
    if (t <= 0.0f) return 0.0f;
    if (t >= 1.0f) return 1.0f;
    float u = t;
    for (int i = 0; i < 6; i++) {
        float v  = 1.0f - u;
        float bx = 3.0f * v * v * u * x1 + 3.0f * v * u * u * x2 + u * u * u;
        float dx = 3.0f * v * v * x1 + 6.0f * v * u * (x2 - x1) + 3.0f * u * u * (1.0f - x2);
        float e  = bx - t;
        if (std::fabs(e) < 1e-4f || std::fabs(dx) < 1e-6f) break;
        u = clamp01(u - e / dx);
    }
    float rv = 1.0f - u;
    return 3.0f * rv * rv * u * y1 + 3.0f * rv * u * u * y2 + u * u * u;
}

float genieFade(float p) {
    return 1.0f - smoothstepf(0.86f, 1.0f, p);
}

float genieScurve(float u) {
    float us = std::pow(clamp01(u), 1.22f);
    return 0.5f - 0.5f * std::cos(3.14159265f * us);
}

// Compute warped left, right, and y for normalized window row v in [0, 1].
void genieStripRow(float p, float v, const float win[4], const float slot[4], float& outL, float& outR, float& outY) {
    float fT     = clamp01(p / 0.42f);
    float funnel = 0.5f - 0.5f * std::cos(3.14159265f * fT);

    float start = 0.34f * (1.0f - v) + 0.06f * v;
    float end   = 1.00f * (1.0f - v) + 0.80f * v;
    float u     = clamp01((p - start) / (end - start));
    float ky    = cubicBezier(u, 0.32f, 0.0f, 0.22f, 1.0f);

    float y0 = win[1] + v * win[3];
    float y1 = slot[1] + v * slot[3];
    outY     = y0 + (y1 - y0) * ky;

    float yTop = win[1];
    float yBot = std::max(slot[1], yTop + 40.0f);
    float uY   = clamp01((outY - yTop) / (yBot - yTop));
    float kx   = genieScurve(uY) * funnel;

    outL = win[0] + (slot[0] - win[0]) * kx;
    outR = (win[0] + win[2]) + ((slot[0] + slot[2]) - (win[0] + win[2])) * kx;
}

GLuint g_program      = 0;
GLuint g_vao          = 0;
GLuint g_vbo          = 0;
GLint  g_uTex         = -1;
GLint  g_uOutSize     = -1;
GLint  g_uWinSize     = -1;
GLint  g_uRadius      = -1;
GLint  g_uAlpha       = -1;
GLint  g_uForceOpaque = -1;
bool   g_glFailed     = false;

GLuint compileShader(GLenum type, const char* src) {
    GLuint s = glCreateShader(type);
    glShaderSource(s, 1, &src, nullptr);
    glCompileShader(s);
    GLint ok = 0;
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        glDeleteShader(s);
        return 0;
    }
    return s;
}

bool ensureGLResources() {
    if (g_program != 0) return true;
    if (g_glFailed) return false;

    GLuint vs = compileShader(GL_VERTEX_SHADER, kVertSrc);
    GLuint fs = compileShader(GL_FRAGMENT_SHADER, kFragSrc);
    if (!vs || !fs) {
        if (vs) glDeleteShader(vs);
        if (fs) glDeleteShader(fs);
        g_glFailed = true;
        return false;
    }

    g_program = glCreateProgram();
    glAttachShader(g_program, vs);
    glAttachShader(g_program, fs);
    glLinkProgram(g_program);
    glDeleteShader(vs);
    glDeleteShader(fs);

    GLint ok = 0;
    glGetProgramiv(g_program, GL_LINK_STATUS, &ok);
    if (!ok) {
        glDeleteProgram(g_program);
        g_program  = 0;
        g_glFailed = true;
        return false;
    }

    g_uTex         = glGetUniformLocation(g_program, "uTex");
    g_uOutSize     = glGetUniformLocation(g_program, "uOutSize");
    g_uWinSize     = glGetUniformLocation(g_program, "uWinSize");
    g_uRadius      = glGetUniformLocation(g_program, "uRadius");
    g_uAlpha       = glGetUniformLocation(g_program, "uAlpha");
    g_uForceOpaque = glGetUniformLocation(g_program, "uForceOpaque");

    glGenVertexArrays(1, &g_vao);
    glGenBuffers(1, &g_vbo);
    glBindVertexArray(g_vao);
    glBindBuffer(GL_ARRAY_BUFFER, g_vbo);
    glBufferData(GL_ARRAY_BUFFER, sizeof(MeshVertex) * kVertexCount, nullptr, GL_DYNAMIC_DRAW);
    glEnableVertexAttribArray(0);
    glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, sizeof(MeshVertex), reinterpret_cast<void*>(offsetof(MeshVertex, x)));
    glEnableVertexAttribArray(1);
    glVertexAttribPointer(1, 2, GL_FLOAT, GL_FALSE, sizeof(MeshVertex), reinterpret_cast<void*>(offsetof(MeshVertex, u)));
    glBindVertexArray(0);
    glBindBuffer(GL_ARRAY_BUFFER, 0);
    return true;
}

void destroyGLResources() {
    if (g_vbo) {
        glDeleteBuffers(1, &g_vbo);
        g_vbo = 0;
    }
    if (g_vao) {
        glDeleteVertexArrays(1, &g_vao);
        g_vao = 0;
    }
    if (g_program) {
        glDeleteProgram(g_program);
        g_program = 0;
    }
    g_glFailed = false;
}

void spawnMinimizeAsync(void* data) {
    auto* addr = static_cast<std::string*>(data);
    std::string target = *addr;
    delete addr;

    pid_t pid = ::fork();
    if (pid == 0) {
        // Double-fork so compositor never waits on or leaks child zombies.
        pid_t grand = ::fork();
        if (grand == 0) {
            int devnull = ::open("/dev/null", O_RDWR | O_CLOEXEC);
            if (devnull >= 0) {
                ::dup2(devnull, STDIN_FILENO);
                ::dup2(devnull, STDOUT_FILENO);
                ::dup2(devnull, STDERR_FILENO);
                if (devnull > STDERR_FILENO) ::close(devnull);
            }
            const char* argv[] = {"omarchy-hyprland-window-minimize", target.c_str(), nullptr};
            ::execvp(argv[0], const_cast<char* const*>(argv));
            ::_exit(127);
        }
        ::_exit(0);
    }
    if (pid > 0) {
        int status = 0;
        (void)::waitpid(pid, &status, 0);
    }
}

class CGenieTransformer final : public Render::IWindowTransformer {
  public:
    explicit CGenieTransformer(PHLWINDOWREF window) : m_window(window) {}

    void trigger(bool restore, bool hideAfter, double durationSec = kGenieDurationSec) {
        m_restore     = restore;
        m_hideAfter   = hideAfter;
        m_durationSec = std::max(0.12, durationSec);
        m_start       = std::chrono::steady_clock::now();
        m_active      = true;
        if (auto w = m_window.lock(); w)
            g_pHyprRenderer->damageWindow(w, true);
    }

    int  priority() const override { return 10; }
    bool active() const override { return m_active; }
    bool blocksDirectScanout() const override { return m_active; }
    bool allocatesOutputBuffer() const override { return true; }

    CBox transformedExtents(const CBox& currentBox) const override {
        if (!m_active) return currentBox;
        auto w = m_window.lock();
        if (!w) return currentBox;
        auto mon = w->m_monitor.lock();
        if (!mon) return currentBox;
        // Expand output box only enough to cover both the window and bottom-center dock slot.
        double sx = mon->m_position.x;
        double sy = mon->m_position.y;
        double sw = mon->m_size.x;
        double sh = mon->m_size.y;
        double x0 = std::min(currentBox.x, sx + sw * 0.5 - 32.0);
        double y0 = std::min(currentBox.y, sy + sh - 68.0);
        double x1 = std::max(currentBox.x + currentBox.w, sx + sw * 0.5 + 32.0);
        double y1 = std::max(currentBox.y + currentBox.h, sy + sh);
        return CBox{x0, y0, x1 - x0, y1 - y0};
    }

    CBox transformBoxForDamage(const CBox& currentBox) const override {
        return transformedExtents(currentBox);
    }

    Render::SWindowTransformBuffer transform(Render::CRenderContext& ctx, const Render::SWindowTransformBuffer& in,
                                             const Render::SWindowTransformContext& context) override {
        if (!m_active || !in.framebuffer || !in.framebuffer->getTexture())
            return in;

        auto inTex = in.framebuffer->getTexture();
        if (inTex->m_texID == 0 || inTex->m_type == Render::TEXTURE_EXTERNAL)
            return in;

        auto elapsed = std::chrono::duration<double>(std::chrono::steady_clock::now() - m_start).count();
        float rawT   = static_cast<float>(std::clamp(elapsed / m_durationSec, 0.0, 1.0));
        float p      = m_restore ? (1.0f - rawT) : rawT;

        if (!ensureGLResources()) {
            m_active = false;
            return in;
        }

        auto mon = context.monitor.lock();
        double scale = mon ? mon->m_scale : 1.0;
        CBox outPx   = Render::pixelBoxForLogical(context.outputBox, scale);
        int  outW    = std::max(1, static_cast<int>(std::ceil(outPx.w)));
        int  outH    = std::max(1, static_cast<int>(std::ceil(outPx.h)));

        if (!m_outFB)
            m_outFB = makeShared<Render::GL::CGLFramebuffer>("wacos-genie-out");
        if (!m_outFB->isAllocated() || static_cast<int>(m_outFB->m_size.x) != outW || static_cast<int>(m_outFB->m_size.y) != outH ||
            m_outFB->m_drmFormat != DRM_FORMAT_ARGB8888) {
            m_outFB->alloc(outW, outH, DRM_FORMAT_ARGB8888);
        }
        if (auto outTex = m_outFB->getTexture(); outTex)
            outTex->m_opaque = false;
        m_outFB->setImageDescription(in.framebuffer->imageDescription());

        double monW = mon ? mon->m_size.x * scale : outW;
        double monH = mon ? mon->m_size.y * scale : outH;
        CBox winPx  = in.box;
        float winArr[4] = {
            static_cast<float>(winPx.x),
            static_cast<float>(winPx.y),
            std::max(1.0f, static_cast<float>(winPx.w)),
            std::max(1.0f, static_cast<float>(winPx.h)),
        };
        float slotW = static_cast<float>(44.0 * scale);
        float slotH = static_cast<float>(44.0 * scale);
        float slotArr[4] = {
            static_cast<float>(monW * 0.5 - slotW * 0.5),
            static_cast<float>(monH - slotH - 12.0 * scale),
            slotW,
            slotH,
        };

        MeshVertex verts[kVertexCount];
        const float outOriginX = static_cast<float>(outPx.x);
        const float outOriginY = static_cast<float>(outPx.y);
        for (int r = 0; r <= kMeshRows; r++) {
            float v = static_cast<float>(r) / static_cast<float>(kMeshRows);
            float xl = 0.0f, xr = 0.0f, y = 0.0f;
            genieStripRow(p, v, winArr, slotArr, xl, xr, y);
            // Tiny 0.5px horizontal pad keeps SDF AA intact at the curved funnel edges.
            const float pad = 1.0f;
            const float uPad = pad / winArr[2];
            verts[2 * r]     = {xl - pad - outOriginX, y - outOriginY, -uPad, v};
            verts[2 * r + 1] = {xr + pad - outOriginX, y - outOriginY, 1.0f + uPad, v};
        }

        // Save GL state that Hyprland may rely on (crucially scissor/colorMask/blend/cull).
        GLint prevFBO = 0, prevProg = 0, prevVAO = 0, prevVBO = 0, prevTex = 0, prevActive = 0;
        GLint prevWrapS = GL_CLAMP_TO_EDGE, prevWrapT = GL_CLAMP_TO_EDGE;
        GLint prevVP[4] = {0, 0, 0, 0};
        GLboolean prevColorMask[4] = {GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE};
        GLfloat prevClear[4] = {0.f, 0.f, 0.f, 0.f};
        GLboolean prevBlend   = glIsEnabled(GL_BLEND);
        GLboolean prevScissor = glIsEnabled(GL_SCISSOR_TEST);
        GLboolean prevStencil = glIsEnabled(GL_STENCIL_TEST);
        GLboolean prevDepth   = glIsEnabled(GL_DEPTH_TEST);
        GLboolean prevCull    = glIsEnabled(GL_CULL_FACE);
        glGetIntegerv(GL_FRAMEBUFFER_BINDING, &prevFBO);
        glGetIntegerv(GL_CURRENT_PROGRAM, &prevProg);
        glGetIntegerv(GL_VERTEX_ARRAY_BINDING, &prevVAO);
        glGetIntegerv(GL_ARRAY_BUFFER_BINDING, &prevVBO);
        glGetIntegerv(GL_ACTIVE_TEXTURE, &prevActive);
        glGetIntegerv(GL_VIEWPORT, prevVP);
        glGetBooleanv(GL_COLOR_WRITEMASK, prevColorMask);
        glGetFloatv(GL_COLOR_CLEAR_VALUE, prevClear);

        glActiveTexture(GL_TEXTURE0);
        glGetIntegerv(GL_TEXTURE_BINDING_2D, &prevTex);

        m_outFB->bind();
        glViewport(0, 0, outW, outH);
        glDisable(GL_SCISSOR_TEST);
        glDisable(GL_STENCIL_TEST);
        glDisable(GL_DEPTH_TEST);
        glDisable(GL_CULL_FACE);
        glDisable(GL_BLEND);
        glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
        glClearColor(0.f, 0.f, 0.f, 0.f);
        glClear(GL_COLOR_BUFFER_BIT);

        glUseProgram(g_program);
        glBindTexture(GL_TEXTURE_2D, inTex->m_texID);
        glGetTexParameteriv(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, &prevWrapS);
        glGetTexParameteriv(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, &prevWrapT);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);

        glUniform1i(g_uTex, 0);
        glUniform2f(g_uOutSize, static_cast<float>(outW), static_cast<float>(outH));
        glUniform2f(g_uWinSize, winArr[2], winArr[3]);
        glUniform1f(g_uRadius, static_cast<float>(10.0 * scale));
        glUniform1f(g_uAlpha, genieFade(p));
        glUniform1f(g_uForceOpaque, (inTex->m_opaque || inTex->m_type == Render::TEXTURE_RGBX) ? 1.0f : 0.0f);

        glBindVertexArray(g_vao);
        glBindBuffer(GL_ARRAY_BUFFER, g_vbo);
        glBufferSubData(GL_ARRAY_BUFFER, 0, sizeof(verts), verts);
        glDrawArrays(GL_TRIANGLE_STRIP, 0, kVertexCount);

        // Restore GL state completely.
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, prevWrapS);
        glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, prevWrapT);
        glBindTexture(GL_TEXTURE_2D, prevTex);
        glActiveTexture(prevActive);
        glBindBuffer(GL_ARRAY_BUFFER, prevVBO);
        glBindVertexArray(prevVAO);
        glUseProgram(prevProg);
        glBindFramebuffer(GL_FRAMEBUFFER, prevFBO);
        glViewport(prevVP[0], prevVP[1], prevVP[2], prevVP[3]);
        glColorMask(prevColorMask[0], prevColorMask[1], prevColorMask[2], prevColorMask[3]);
        glClearColor(prevClear[0], prevClear[1], prevClear[2], prevClear[3]);
        if (prevBlend) glEnable(GL_BLEND);
        if (prevScissor) glEnable(GL_SCISSOR_TEST);
        if (prevStencil) glEnable(GL_STENCIL_TEST);
        if (prevDepth) glEnable(GL_DEPTH_TEST);
        if (prevCull) glEnable(GL_CULL_FACE);

        auto w = m_window.lock();
        if (rawT >= 1.0f) {
            m_active = false;
            if (m_hideAfter && w && g_pCompositor && g_pCompositor->m_wlEventLoop) {
                auto* addr = new std::string(std::format("0x{:x}", reinterpret_cast<uintptr_t>(w.get())));
                wl_event_loop_add_idle(g_pCompositor->m_wlEventLoop, spawnMinimizeAsync, addr);
            }
            if (w) {
                g_pHyprRenderer->damageBox(transformedExtents(context.currentBox));
                g_pHyprRenderer->damageWindow(w, true);
            }
        } else if (w) {
            g_pHyprRenderer->damageBox(transformedExtents(context.currentBox));
            g_pHyprRenderer->damageWindow(w, true);
        }

        return Render::SWindowTransformBuffer{
            .framebuffer = m_outFB,
            .box         = outPx,
            .success     = true,
        };
    }

  private:
    PHLWINDOWREF                         m_window;
    SP<Render::GL::CGLFramebuffer>       m_outFB;
    std::chrono::steady_clock::time_point m_start;
    double                               m_durationSec = kGenieDurationSec;
    bool                                 m_restore     = false;
    bool                                 m_hideAfter   = false;
    bool                                 m_active      = false;
};

PHLWINDOW findWindow(const std::string& arg) {
    if (arg.empty())
        return Desktop::focusState()->window();
    std::string clean = arg;
    if (clean.starts_with("address:")) clean = clean.substr(8);
    if (clean.starts_with("0x") || clean.starts_with("0X")) clean = clean.substr(2);
    uintptr_t target = 0;
    std::istringstream iss(clean);
    if (!(iss >> std::hex >> target) || target == 0)
        return Desktop::focusState()->window();
    for (auto const& w : Desktop::windowState()->windows()) {
        if (reinterpret_cast<uintptr_t>(w.get()) == target)
            return w;
    }
    return nullptr;
}

void runGenie(PHLWINDOW w, bool restore, bool hideAfter) {
    if (!w) return;
    auto& list = w->effects().transformers();
    if (!list) return;
    auto* t = list->get<CGenieTransformer>();
    if (!t)
        t = list->emplace<CGenieTransformer>(w);
    if (t)
        t->trigger(restore, hideAfter, kGenieDurationSec);
}

} // namespace

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

static int               g_sockFd      = -1;
static wl_event_source*  g_sockSource  = nullptr;
static std::string       g_sockPath;

static int onSocketReadable(int fd, uint32_t mask, void*) {
    if (mask & (WL_EVENT_ERROR | WL_EVENT_HANGUP)) return 0;
    for (;;) {
        int cfd = ::accept4(fd, nullptr, nullptr, SOCK_NONBLOCK | SOCK_CLOEXEC);
        if (cfd < 0) break;
        char buf[128] = {};
        ssize_t n = ::read(cfd, buf, sizeof(buf) - 1);
        if (n > 0) {
            std::string line(buf, static_cast<size_t>(n));
            while (!line.empty() && (line.back() == '\n' || line.back() == '\r' || line.back() == ' '))
                line.pop_back();
            std::istringstream iss(line);
            std::string cmd, arg;
            iss >> cmd >> arg;
            const char* reply = "err\n";
            if (cmd == "minimize") {
                if (auto w = findWindow(arg)) {
                    runGenie(w, false, true);
                    reply = "ok\n";
                }
            } else if (cmd == "restore") {
                if (auto w = findWindow(arg)) {
                    runGenie(w, true, false);
                    reply = "ok\n";
                }
            } else if (cmd == "demo") {
                if (auto w = Desktop::focusState()->window()) {
                    runGenie(w, arg == "restore", false);
                    reply = "ok\n";
                }
            }
            (void)::write(cfd, reply, std::strlen(reply));
        }
        ::close(cfd);
    }
    return 0;
}

static void startControlSocket() {
    const char* rt = std::getenv("XDG_RUNTIME_DIR");
    g_sockPath = std::string(rt ? rt : "/tmp") + "/wacos-genie.sock";
    ::unlink(g_sockPath.c_str());

    g_sockFd = ::socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (g_sockFd < 0) return;

    sockaddr_un addr{};
    addr.sun_family = AF_UNIX;
    std::strncpy(addr.sun_path, g_sockPath.c_str(), sizeof(addr.sun_path) - 1);
    if (::bind(g_sockFd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0 || ::listen(g_sockFd, 8) != 0) {
        ::close(g_sockFd);
        g_sockFd = -1;
        return;
    }

    if (g_pCompositor && g_pCompositor->m_wlEventLoop) {
        g_sockSource = wl_event_loop_add_fd(g_pCompositor->m_wlEventLoop, g_sockFd, WL_EVENT_READABLE, onSocketReadable, nullptr);
    }
}

static void stopControlSocket() {
    if (g_sockSource) {
        wl_event_source_remove(g_sockSource);
        g_sockSource = nullptr;
    }
    if (g_sockFd >= 0) {
        ::close(g_sockFd);
        g_sockFd = -1;
    }
    if (!g_sockPath.empty()) {
        ::unlink(g_sockPath.c_str());
        g_sockPath.clear();
    }
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;

    startControlSocket();

    HyprlandAPI::addDispatcherV2(handle, "wacos-genie:minimize", [](std::string arg) -> SDispatchResult {
        auto w = findWindow(arg);
        if (!w) return {.success = false, .error = "window not found"};
        runGenie(w, false, true);
        return {};
    });

    HyprlandAPI::addDispatcherV2(handle, "wacos-genie:restore", [](std::string arg) -> SDispatchResult {
        auto w = findWindow(arg);
        if (!w) return {.success = false, .error = "window not found"};
        runGenie(w, true, false);
        return {};
    });

    HyprlandAPI::addDispatcherV2(handle, "wacos-genie:demo", [](std::string arg) -> SDispatchResult {
        auto w = Desktop::focusState()->window();
        if (!w) return {.success = false, .error = "no active window"};
        bool restore = (arg == "restore");
        runGenie(w, restore, false);
        return {};
    });

    return {"wacos-genie", "Native GLSL macOS Genie window warp transformer (WacOS genio.rs port)", "omarchy-macshell", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    stopControlSocket();
    destroyGLResources();
}
