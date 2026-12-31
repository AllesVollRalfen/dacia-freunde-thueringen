from django.db import models
from django.templatetags.static import static
from django.utils import timezone

from modelcluster.fields import ParentalKey

from wagtail.models import Page, Orderable
from wagtail.fields import RichTextField
from wagtail.admin.panels import FieldPanel, InlinePanel, MultiFieldPanel
from wagtail.contrib.settings.models import BaseSiteSetting, register_setting
from wagtail.images.models import Image, SourceImageIOError


def _website_image(label):
    return models.ForeignKey(
        Image, verbose_name=label, null=True, blank=True,
        on_delete=models.SET_NULL, related_name="+",
    )


def _image_url(image, spec, fallback):
    if image:
        try:
            return image.get_rendition(spec).url
        except SourceImageIOError:
            # Keep the site usable if a media file is missing after a restore.
            pass
    return static(f"home/img/{fallback}")


@register_setting(icon="image")
class WebsiteImages(BaseSiteSetting):
    logo = _website_image("Hauptlogo in der Navigation")
    favicon = _website_image("Browser-Symbol (Favicon)")
    hero_image = _website_image("Titelbild im Kopfbereich")
    hero_watermark = _website_image("Wasserzeichen im Kopfbereich")
    page_watermark = _website_image("Wasserzeichen neben dem Seitentitel")
    intro_image = _website_image("Foto bei „Wer wir sind“")
    event_background = _website_image("Hintergrund des Countdowns")
    quote_watermark = _website_image("Wasserzeichen im Zitat")
    footer_logo = _website_image("Logo in der Fußzeile")
    footer_map = _website_image("Grafik rechts in der Fußzeile")

    # Load the optional images in the same query as the site settings.
    select_related = [
        "logo", "favicon", "hero_image", "hero_watermark", "page_watermark",
        "intro_image", "event_background", "quote_watermark", "footer_logo", "footer_map",
    ]

    panels = [
        MultiFieldPanel([
            FieldPanel("logo", help_text=(
                "Am besten mit transparentem Hintergrund. Dieses Logo wird auch für "
                "die Fußzeile und alle Wasserzeichen verwendet, sofern dort kein eigenes Bild gewählt ist."
            )),
            FieldPanel("favicon", help_text="Quadratisches Motiv für den Browser-Tab, mindestens 64 × 64 Pixel."),
        ], heading="Logo und Browser-Symbol"),
        MultiFieldPanel([
            FieldPanel("hero_image", help_text=(
                "Breites Querformat für alle Seiten. Der Text steht links, das Hauptmotiv sollte rechts liegen."
            )),
            FieldPanel("hero_watermark", help_text="Dezentes Motiv rechts über dem Titelbild."),
            FieldPanel("page_watermark", help_text="Für Standardseiten, Team, Galerie, News- und Treffenübersicht."),
        ], heading="Kopfbereich und Unterseiten"),
        MultiFieldPanel([
            FieldPanel("intro_image", help_text="Foto neben dem Begrüßungstext. Ein Querformat eignet sich besonders gut."),
            FieldPanel("event_background", help_text=(
                "Erscheint bei „Nächstes Treffen“, sobald ein zukünftiger Termin vorliegt. "
                "Das Foto des Termins selbst bleibt unverändert."
            )),
            FieldPanel("quote_watermark", help_text="Hinter dem Zitat am Ende der Startseite."),
        ], heading="Startseite"),
        MultiFieldPanel([
            FieldPanel("footer_logo", help_text="Optionales Logo für den dunklen Hintergrund."),
            FieldPanel("footer_map", help_text="Ersetzt die Thüringen-Karte auf großen Bildschirmen."),
        ], heading="Fußzeile"),
    ]

    class Meta:
        verbose_name = "Website-Bilder"
        verbose_name_plural = "Website-Bilder"

    @property
    def logo_url(self):
        return _image_url(self.logo, "max-600x360", "dft_logo.webp")

    @property
    def favicon_url(self):
        return _image_url(self.favicon, "fill-64x64|format-png", "favicon.png")

    @property
    def hero_image_url(self):
        return _image_url(self.hero_image, "max-2560x1600", "hero.png")

    @property
    def hero_watermark_url(self):
        return _image_url(self.hero_watermark or self.logo, "max-860x600", "dft_logo.webp")

    @property
    def page_watermark_url(self):
        return _image_url(self.page_watermark or self.logo, "max-520x360", "dft_logo_black.png")

    @property
    def intro_image_url(self):
        return _image_url(self.intro_image, "fill-1350x720", "hero.png")

    @property
    def event_background_url(self):
        return _image_url(self.event_background, "max-1600x1200", "hero.png")

    @property
    def quote_watermark_url(self):
        return _image_url(self.quote_watermark or self.logo, "max-600x360", "dft_logo.webp")

    @property
    def footer_logo_url(self):
        return _image_url(self.footer_logo or self.logo, "max-600x360", "dft_logo.webp")

    @property
    def footer_map_url(self):
        return _image_url(self.footer_map, "max-500x500", "thueringen_outline.png")


class HomePage(Page):
    hero_title = models.CharField(max_length=255, blank=True)
    hero_subtitle = models.CharField(max_length=255, blank=True)
    intro = RichTextField(blank=True)
    community_text = RichTextField(blank=True)

    content_panels = Page.content_panels + [
    
        FieldPanel("hero_title"),
        FieldPanel("hero_subtitle"),
        FieldPanel("intro"),
        FieldPanel("community_text"),
    ]
    def get_context(self, request):
        context = super().get_context(request)

        context["latest_news"] = (
            NewsPage.objects.live()
            .order_by("-date")[:3]
        )
        
        today = timezone.localdate()

        context["next_event"] = (
            EventPage.objects.live()
            .filter(start_date__gte=today)
            .order_by("start_date", "start_time")
            .first()
        )

        gallery_page = GalleryPage.objects.live().first()

        if gallery_page:
            context["home_gallery_images"] = gallery_page.gallery_images.all()[:7]
        else:
            context["home_gallery_images"] = []

        return context

class StandardPage(Page):
    intro = RichTextField(blank=True)
    body = RichTextField(blank=True)

    content_panels = Page.content_panels + [
        FieldPanel("intro"),
        FieldPanel("body"),
    ]


class GalleryPage(Page):
    intro = RichTextField(blank=True)
    body = RichTextField(blank=True)

    content_panels = Page.content_panels + [
        FieldPanel("intro"),
        FieldPanel("body"),
        InlinePanel("gallery_images", label="Galeriebilder"),
    ]


class GalleryImage(Orderable):
    page = ParentalKey(
        GalleryPage,
        on_delete=models.CASCADE,
        related_name="gallery_images"
    )
    image = models.ForeignKey(
        Image,
        on_delete=models.CASCADE,
        related_name="+"
    )
    caption = models.CharField("Bildbeschreibung", max_length=255, blank=True)

    panels = [
        FieldPanel("image"),
        FieldPanel("caption"),
    ]
    
class NewsIndexPage(Page):
    intro = RichTextField(blank=True)

    content_panels = Page.content_panels + [
        FieldPanel("intro"),
    ]


class NewsPage(Page):
    date = models.DateField("Datum")
    intro = models.CharField("Kurztext", max_length=255, blank=True)
    body = RichTextField("Inhalt", blank=True)
    image = models.ForeignKey(
        Image,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="+"
    )

    content_panels = Page.content_panels + [
        FieldPanel("date"),
        FieldPanel("intro"),
        FieldPanel("image"),
        FieldPanel("body"),
    ]    
    
class TeamPage(Page):
    intro = RichTextField(blank=True)
    body = RichTextField(blank=True)

    content_panels = Page.content_panels + [
        FieldPanel("intro"),
        FieldPanel("body"),
        InlinePanel("team_members", label="Teammitglieder"),
    ]


class TeamMember(Orderable):
    page = ParentalKey(
        TeamPage,
        on_delete=models.CASCADE,
        related_name="team_members"
    )
    name = models.CharField("Name", max_length=255)
    role = models.CharField("Funktion", max_length=255)
    location = models.CharField("Ort / Region", max_length=255, blank=True)
    description = models.TextField("Beschreibung", blank=True)
    image = models.ForeignKey(
        Image,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="+"
    )

    panels = [
        FieldPanel("name"),
        FieldPanel("role"),
        FieldPanel("location"),
        FieldPanel("description"),
        FieldPanel("image"),
    ]
    
class EventIndexPage(Page):
    intro = RichTextField(blank=True)

    content_panels = Page.content_panels + [
        FieldPanel("intro"),
    ]


class EventPage(Page):
    start_date = models.DateField("Startdatum")
    end_date = models.DateField("Enddatum", null=True, blank=True)
    start_time = models.TimeField("Uhrzeit", null=True, blank=True)
    location = models.CharField("Ort", max_length=255, blank=True)
    intro = models.CharField("Kurzbeschreibung", max_length=255, blank=True)
    body = RichTextField("Beschreibung", blank=True)
    image = models.ForeignKey(
        Image,
        null=True,
        blank=True,
        on_delete=models.SET_NULL,
        related_name="+"
    )

    content_panels = Page.content_panels + [
        FieldPanel("start_date"),
        FieldPanel("end_date"),
        FieldPanel("start_time"),
        FieldPanel("location"),
        FieldPanel("intro"),
        FieldPanel("image"),
        FieldPanel("body"),
    ]    