import httpx
import pytest
from PIL import Image, ImageDraw

from capture.quality import check_image, guidance_for
from pipeline import ask_page, describe_page

ENV = {"VLM_PROVIDER": "lmstudio", "LMSTUDIO_BASE_URL": "http://x/v1", "LMSTUDIO_MODEL": "m"}


def page(tmp_path, name="ok.png", kind="ok"):
    """Trang giả: nền trắng, nhiều chữ nhỏ và đường kẻ (sắc nét) hoặc biến thể lỗi."""
    im = Image.new("RGB", (900, 600), "white")
    d = ImageDraw.Draw(im)
    for y in range(40, 560, 24):
        d.text((40, y), "Thu Hai 40  Thu Ba 30  Thu Tu 25  Thu Nam 18", fill="black")
        d.line((30, y + 18, 860, y + 18), fill="black")
    if kind == "dark":
        im = im.point(lambda v: int(v * 0.05))
    elif kind == "blur":
        from PIL import ImageFilter
        im = im.filter(ImageFilter.GaussianBlur(5)).point(lambda v: min(255, int(v * 0.5 + 100)))
    elif kind == "white":  # cháy sáng: chữ còn nhưng gần như mất tương phản
        im = im.point(lambda v: 200 + v // 5)
    p = tmp_path / name
    im.save(p)
    return p


def vlm_calls(counter):
    def post(payload, api_key, base_url, timeout=None):
        counter.append(1)
        return httpx.Response(200, json={"choices": [{"message": {"content": "1. Chủ đề: bảng."}, "finish_reason": "stop"}]})
    return post


def test_gate_accepts_sharp_page_and_rejects_dark_blur_overexposed(tmp_path):
    assert check_image(page(tmp_path)).ok
    assert check_image(page(tmp_path, "d.png", "dark")).issues == ("dark",)
    assert check_image(page(tmp_path, "b.png", "blur")).issues == ("blur",)
    assert check_image(page(tmp_path, "w.png", "white")).issues == ("glare",)


def test_dark_background_but_readable_is_warned_not_blocked():
    """Nền tối, chữ sáng (bìa sách, màn hình số): độ sáng trung bình ~52 từng bị chặn là "tối"."""
    im = Image.new("RGB", (900, 600), (20, 30, 60))
    d = ImageDraw.Draw(im)
    for y in range(40, 560, 24):
        d.rectangle((40, y, 860, y + 2), fill="white")
    r = check_image(im)
    assert r.metrics["mean"] < 60 and r.metrics["p95"] >= 200
    assert r.ok and r.issues == () and r.warnings == ("dark",)


@pytest.mark.parametrize("kind,issue", [("dark", "dark"), ("blur", "blur")])
def test_bad_capture_is_blocked_before_calling_vlm(tmp_path, kind, issue):
    calls = []
    r = describe_page(page(tmp_path, "x.png", kind), post=vlm_calls(calls), env=ENV, image_id="i1")
    assert r.status == "unreadable" and not calls and r.image_id == "i1" and r.meta is None
    assert r.summary_vi == guidance_for([issue]) and r.uncertainties == [f"capture_gate:{issue}"]


def test_good_capture_reaches_vlm_and_gate_can_be_disabled(tmp_path):
    calls = []
    assert describe_page(page(tmp_path), post=vlm_calls(calls), env=ENV).status == "ok" and calls
    calls.clear()
    assert describe_page(page(tmp_path, "d.png", "dark"), gate=False, post=vlm_calls(calls), env=ENV).status == "ok"
    assert calls


@pytest.mark.parametrize("tra_loi,prompt", [
    ("3", "b0s_v2"), ("6.", "b0s_v2"), ("**7**", "b0s_v2"),
    ("1", "b0g_v1"), ("2. Biểu đồ", "b0g_v1"), ("không rõ", "b0g_v1"), ("45", "b0g_v1"),  # không chắc thì như học liệu
])
def test_image_kind_picks_prompt(tmp_path, tra_loi, prompt):
    seen = []

    def post(payload, api_key, base_url, timeout=None):
        seen.append(payload)
        text = tra_loi if len(seen) == 1 else "Một cái cốc màu trắng đặt trên bàn."
        return httpx.Response(200, json={"choices": [{"message": {"content": text}, "finish_reason": "stop"}]})

    r = describe_page(page(tmp_path), post=post, env=ENV)
    assert len(seen) == 2 and seen[0]["max_tokens"] < 20
    assert r.status == "ok" and r.meta.prompt_id == prompt


@pytest.mark.parametrize("loai,ten", [("1", "nho.png"), ("6", "to.png")])
def test_everyday_photo_uses_full_image_and_study_page_uses_small(tmp_path, loai, ten):
    from vlm.client import file_to_data_url
    nho, to = page(tmp_path, "nho.png"), tmp_path / "to.png"
    Image.open(nho).resize((1200, 800)).save(to)
    seen = []

    def post(payload, api_key, base_url, timeout=None):
        seen.append(payload)
        text = loai if len(seen) == 1 else "Một góc phố."
        return httpx.Response(200, json={"choices": [{"message": {"content": text}, "finish_reason": "stop"}]})

    describe_page(nho, full_image=to, post=post, env=ENV)
    assert seen[1]["messages"][0]["content"][1]["image_url"]["url"] == file_to_data_url(tmp_path / ten)


@pytest.mark.parametrize("tra_loi,goi_lai", [
    ("TRANG SÁCH", True), ("**Trang sách.**", True), ("TRANG SÁCH: Mặt trời xanh của tôi.", True),
    ("Trang sách mở ra trên bàn, bên cạnh là cái cốc.", False),
])
def test_everyday_prompt_can_hand_a_book_page_back(tmp_path, tra_loi, goi_lai):
    """Trang sách nhiều tranh bị nhận nhầm thành cảnh vật: prompt đời thường trả "TRANG SÁCH" thì tả lại bằng prompt học
    liệu với ảnh thu nhỏ, như khi nhận đúng ngay từ đầu."""
    from vlm.client import file_to_data_url
    nho, to = page(tmp_path, "nho.png"), tmp_path / "to.png"
    Image.open(nho).resize((1200, 800)).save(to)
    seen = []

    def post(payload, api_key, base_url, timeout=None):
        seen.append(payload)
        text = ["6", tra_loi, "1. Chủ đề: bài thơ."][len(seen) - 1]
        return httpx.Response(200, json={"choices": [{"message": {"content": text}, "finish_reason": "stop"}]})

    r = describe_page(nho, full_image=to, image_id="a", post=post, env=ENV)
    assert r.status == "ok" and r.image_id == "a"
    assert r.meta.prompt_id == ("b0g_v1" if goi_lai else "b0s_v2") and len(seen) == (3 if goi_lai else 2)
    if goi_lai:
        assert seen[2]["messages"][0]["content"][1]["image_url"]["url"] == file_to_data_url(nho)


@pytest.mark.parametrize("ly_do", ["ảnh bị nhòe toàn bộ.", "ảnh bị nhòe toàn bộ"])
def test_unreadable_always_tells_how_to_retake(tmp_path, ly_do):
    def post(payload, api_key, base_url, timeout=None):
        return httpx.Response(200, json={"choices": [{"message": {"content": f"KHÔNG ĐỌC ĐƯỢC: {ly_do}"},
                                                      "finish_reason": "stop"}]})
    r = describe_page(page(tmp_path), prompt_id="b0s_v2", post=post, env=ENV)
    assert r.status == "unreadable"
    assert r.summary_vi == "ảnh bị nhòe toàn bộ. Bạn giữ máy thật yên, đủ sáng rồi chụp lại nhé."


def test_unreadable_keeps_the_models_own_retake_advice(tmp_path):
    def post(payload, api_key, base_url, timeout=None):
        return httpx.Response(200, json={"choices": [{"message": {
            "content": "KHÔNG ĐỌC ĐƯỢC: ảnh tối. Bạn bật đèn rồi chụp lại nhé."}, "finish_reason": "stop"}]})
    r = describe_page(page(tmp_path), prompt_id="b0s_v2", post=post, env=ENV)
    assert r.summary_vi == "ảnh tối. Bạn bật đèn rồi chụp lại nhé."


def test_classifier_failure_falls_back_to_study_prompt(tmp_path):
    seen = []

    def post(payload, api_key, base_url, timeout=None):
        seen.append(payload)
        if len(seen) == 1:
            raise httpx.ReadTimeout("chậm")
        return httpx.Response(200, json={"choices": [{"message": {"content": "1. Chủ đề: bảng."}, "finish_reason": "stop"}]})

    r = describe_page(page(tmp_path), post=post, env=ENV)
    assert r.status == "ok" and r.meta.prompt_id == "b0g_v1"


def test_explicit_prompt_skips_classifier(tmp_path):
    calls = []
    assert describe_page(page(tmp_path), prompt_id="b0g_v1", post=vlm_calls(calls), env=ENV).status == "ok"
    assert len(calls) == 1


def test_preamble_is_removed(tmp_path):
    def post(payload, api_key, base_url, timeout=None):
        return httpx.Response(200, json={"choices": [{"message": {
            "content": "Đây là mô tả hình ảnh: Một cái cốc trắng. Cốc có quai."}, "finish_reason": "stop"}]})
    r = describe_page(page(tmp_path), prompt_id="b0s_v2", post=post, env=ENV)
    assert r.summary_vi == "Một cái cốc trắng." and r.interpretation_vi.startswith("Một cái cốc")


def test_corrupt_and_missing_images_are_errors_not_exceptions(tmp_path):
    bad = tmp_path / "bad.png"
    bad.write_bytes(b"not an image")
    assert describe_page(bad, env=ENV).error.code == "invalid_image"
    assert describe_page(tmp_path / "none.png", env=ENV).error.code == "invalid_image"


def test_ask_page_delegates(tmp_path):
    def post(payload, api_key, base_url, timeout=None):
        return httpx.Response(200, json={"choices": [{"message": {"content": "Bốn mươi."}, "finish_reason": "stop"}]})
    assert ask_page(page(tmp_path), "Thứ Hai bao nhiêu?", post=post, env=ENV).answer_vi == "Bốn mươi."
