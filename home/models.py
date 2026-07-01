from django.db import models
from django.utils import timezone

from modelcluster.fields import ParentalKey

from wagtail.models import Page, Orderable
from wagtail.fields import RichTextField
from wagtail.admin.panels import FieldPanel, InlinePanel
from wagtail.images.models import Image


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