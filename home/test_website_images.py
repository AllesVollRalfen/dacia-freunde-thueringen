from datetime import timedelta
from tempfile import TemporaryDirectory

from django.conf import settings
from django.contrib.auth import get_user_model
from django.contrib.staticfiles import finders
from django.core.files import File
from django.templatetags.static import static
from django.urls import reverse
from django.utils import timezone
from wagtail.images import get_image_model
from wagtail.models import Site
from wagtail.test.utils import WagtailPageTestCase

from home.models import EventPage, StandardPage, WebsiteImages


class WebsiteImageTests(WagtailPageTestCase):
    def setUp(self):
        super().setUp()
        media = TemporaryDirectory()
        self.addCleanup(media.cleanup)
        # SQLite can reuse IDs for identical files after a test transaction rolls back.
        # Keep Wagtail's cached rendition URLs scoped to the matching media directory.
        self.enterContext(self.settings(
            MEDIA_ROOT=media.name,
            CACHES={
                **settings.CACHES,
                "renditions": {
                    "BACKEND": "django.core.cache.backends.locmem.LocMemCache",
                    "LOCATION": media.name,
                },
            },
        ))
        self.site = Site.objects.get(is_default_site=True)
        self.home = self.site.root_page.specific
        self.images = WebsiteImages.for_site(self.site)

    def image(self, name):
        with open(finders.find("home/img/favicon.png"), "rb") as source:
            return get_image_model().objects.create(
                title=name, file=File(source, name=f"{name}.png"),
                description=f"Beschreibung für {name}",
            )

    def test_existing_images_remain_until_replaced(self):
        response = self.client.get("/")
        self.assertContains(response, static("home/img/hero.png"), count=2)
        self.assertContains(response, static("home/img/dft_logo.webp"), count=4)
        self.assertContains(response, static("home/img/thueringen_outline.png"))
        self.assertContains(response, static("home/img/favicon.png"))
        self.assertRedirects(
            self.client.get(reverse("favicon")), static("home/img/favicon.png"),
            fetch_redirect_response=False,
        )
        self.home.add_child(instance=StandardPage(title="Über uns", slug="ueber-uns"))
        self.assertContains(
            self.client.get("/ueber-uns/"), static("home/img/dft_logo_black.png")
        )

    def test_admin_can_save_and_clear_all_positions(self):
        self.login()
        url = reverse("wagtailsettings:edit", args=["home", "websiteimages", self.site.pk])
        response = self.client.get(url)
        fields = (
            "logo", "favicon", "hero_image", "hero_watermark", "page_watermark",
            "intro_image", "event_background", "quote_watermark", "footer_logo", "footer_map",
        )
        for field in fields:
            self.assertContains(response, f'name="{field}"')
        selected = {field: self.image(field).pk for field in fields}
        self.assertRedirects(self.client.post(url, selected), url, fetch_redirect_response=False)
        self.images.refresh_from_db()
        for field, pk in selected.items():
            self.assertEqual(getattr(self.images, f"{field}_id"), pk)

        self.assertRedirects(
            self.client.post(url, dict.fromkeys(fields, "")), url, fetch_redirect_response=False
        )
        self.images.refresh_from_db()
        for field in fields:
            self.assertIsNone(getattr(self.images, f"{field}_id"))
        self.assertContains(self.client.get("/"), static("home/img/dft_logo.webp"))

    def test_independent_home_images_and_shared_elements(self):
        self.home.add_child(instance=EventPage(
            title="Ausfahrt", slug="ausfahrt", start_date=timezone.localdate() + timedelta(days=2),
        ))
        self.home.add_child(instance=StandardPage(title="Kontakt", slug="kontakt"))
        for field in WebsiteImages.select_related:
            setattr(self.images, field, self.image(field))
        self.images.save()
        for field in WebsiteImages.select_related:
            self.assertIn(f"/{field}.", getattr(self.images, f"{field}_url"))

        response = self.client.get("/")
        self.assertContains(response, f"--hero-image: url('{self.images.hero_image_url}')")
        self.assertContains(response, f"--event-image: url('{self.images.event_background_url}')")
        self.assertContains(response, f'src="{self.images.intro_image_url}"')
        self.assertContains(response, 'alt="Beschreibung für intro_image"')
        self.assertContains(response, f'src="{self.images.quote_watermark_url}"')
        self.assertNotContains(response, static("home/img/hero.png"))
        self.assertNotContains(response, self.images.page_watermark_url)

        for path in ["/", "/kontakt/", reverse("impressum"), reverse("datenschutz"), reverse("search")]:
            with self.subTest(path=path):
                page = self.client.get(path)
                for field in ("logo", "favicon", "hero_image", "hero_watermark", "footer_logo", "footer_map"):
                    self.assertContains(page, getattr(self.images, f"{field}_url"))
                self.assertNotContains(page, static("home/img/dft_logo.webp"))
        self.assertContains(self.client.get("/kontakt/"), self.images.page_watermark_url)
        self.assertRedirects(
            self.client.get(reverse("favicon")), self.images.favicon_url,
            fetch_redirect_response=False,
        )
        self.assertContains(self.client.get("/fehlt/"), self.images.logo_url, status_code=404)

    def test_logo_inheritance_and_deleted_image(self):
        logo = self.image("hauptlogo")
        self.images.logo = logo
        self.images.footer_logo = self.image("fusszeile")
        self.images.save()
        self.assertContains(self.client.get("/"), "hauptlogo.", count=3)
        self.assertIn("hauptlogo.", self.images.page_watermark_url)
        logo.delete()
        response = self.client.get("/")
        self.assertContains(response, static("home/img/dft_logo.webp"), count=3)
        self.assertContains(response, self.images.footer_logo_url)

    def test_event_uses_bounded_rendition(self):
        image = self.image("ausfahrt")
        event = EventPage(
            title="Treffen", slug="treffen-test", start_date=timezone.localdate(), image=image
        )
        self.home.add_child(instance=event)
        page = self.client.get(event.url)
        self.assertContains(page, image.get_rendition("max-1600x1200").url)
        self.assertNotContains(page, image.file.url)
        self.assertNotContains(page, ".original.")

    def test_only_editors_can_view_full_image_in_cms(self):
        image = self.image("treffen")
        preview = reverse("wagtailimages:preview", args=[image.pk, "original"])
        self.assertNotEqual(self.client.get(preview).status_code, 200)
        account = get_user_model().objects.create_user(username="ohne-bildrechte")
        self.client.force_login(account)
        self.assertNotEqual(self.client.get(preview).status_code, 200)
        self.client.logout()
        self.login()
        edit = self.client.get(reverse("wagtailimages:edit", args=[image.pk]))
        self.assertContains(edit, f'href="{preview}"')
        self.assertNotContains(edit, "image-protection.js")
        self.assertNotContains(edit, image.get_rendition("original").url)
        response = self.client.get(preview)
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response["Content-Type"].startswith("image/"))
        response.close()
